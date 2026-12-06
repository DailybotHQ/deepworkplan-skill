#!/usr/bin/env bash
# loop.sh - run a Deep Work Plan to the end with any headless agent CLI.
#
# Usage:
#   loop.sh --plan PLAN_DIR [--max N] [--max-idle N] [--dry-run] -- AGENT_COMMAND...
#
# Each iteration asks the plan tool's next-action step (shared/next_action.py)
# whether the loop goes on; while it does, it runs AGENT_COMMAND with the loop
# prompt in place of an argument that is exactly {prompt}, or appended as its
# last argument when there is none (end a command whose options take several
# values with `--`, or use {prompt}), for example:
#
#   loop.sh --plan .dwp/plans/PLAN_007_x -- claude -p
#   loop.sh --plan .dwp/plans/PLAN_007_x -- claude -p {prompt} --allowedTools "Bash Read"
#   loop.sh --plan .dwp/plans/PLAN_007_x -- codex exec
#   loop.sh --plan .dwp/plans/PLAN_007_x -- gemini -p
#   loop.sh --plan .dwp/plans/PLAN_007_x -- cursor-agent -p
#   loop.sh --plan .dwp/plans/PLAN_007_x -- ak run claude --pick --
#
# The stop decision is the plan's, never the agent's: the loop ends when the
# next-action step reports done, blocked, stalled or unknown
# (guide/loops.md). The driver adds no permission flag: the agent runs with
# exactly the authority its command line and the plan's contract grant.
#
# Exit codes: 0 done . 2 usage . 3 blocked (needs someone; see the plan) .
# 4 stalled (no journal progress for --max-idle runs - recorded as a C7
# blocker on the plan's next task - or the step said so) .
# 5 --max iterations reached . 6 unknown (use the resume flow).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLAN=""
MAX=25
MAX_IDLE=3
DRY_RUN=0

usage() {
    sed -n '2,27p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --plan) [ $# -ge 2 ] || usage; PLAN="$2"; shift 2 ;;
        --max) [ $# -ge 2 ] || usage; MAX="$2"; shift 2 ;;
        --max-idle) [ $# -ge 2 ] || usage; MAX_IDLE="$2"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        --) shift; break ;;
        -h|--help) usage ;;
        *) echo "loop.sh: unknown option $1" >&2; usage ;;
    esac
done

case "$MAX" in ''|*[!0-9]*) echo "loop.sh: --max takes a positive integer" >&2; exit 2 ;; esac
case "$MAX_IDLE" in ''|*[!0-9]*) echo "loop.sh: --max-idle takes a positive integer" >&2; exit 2 ;; esac
[ "$MAX" -ge 1 ] && [ "$MAX_IDLE" -ge 1 ] || { echo "loop.sh: --max and --max-idle are at least 1" >&2; exit 2; }
[ -n "$PLAN" ] || { echo "loop.sh: --plan is required" >&2; exit 2; }
[ -d "$PLAN" ] || { echo "loop.sh: no plan folder $PLAN" >&2; exit 2; }
[ $# -ge 1 ] || [ "$DRY_RUN" -eq 1 ] || { echo "loop.sh: give the agent command after --" >&2; exit 2; }

# {prompt} marks where the prompt goes; without it, the prompt goes last
PLACED=0
TEMPLATE=()
for arg in "$@"; do
    [ "$arg" = "{prompt}" ] && PLACED=1
    TEMPLATE+=("$arg")
done

PROMPT="Continue the Deep Work Plan ${PLAN} in this checkout: run the plan tool's next-action step (next_action.py --nudge) and do the action it prints, then run it again, until it prints loop: stop. On loop: stop (done), finish with the execute flow's Completion section (receipt, export, Final Review) if it has not run yet. If only the developer can unblock it, record the blocker in the plan state. Then stop."

# One read of the next-action step: "<continue> <reason> <action> <task> <seq>"
probe() {
    python3 "$HERE/next_action.py" --plan "$PLAN" --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
loop = d.get("loop") or {}
print("%s %s %s %s %s" % (
    "yes" if loop.get("continue") else "no",
    loop.get("reason") or "-", d.get("action") or "-",
    d.get("task") or "-", d.get("journal_seq")))'
}

finish() {  # finish <reason>
    case "$1" in
        done) echo "loop.sh: plan complete" >&2; exit 0 ;;
        blocked) echo "loop.sh: blocked - see the plan's blocker (status or next_action.py)" >&2; exit 3 ;;
        stalled) echo "loop.sh: stalled - no journal progress" >&2; exit 4 ;;
        *) echo "loop.sh: the records need the resume flow ($1)" >&2; exit 6 ;;
    esac
}

i=0
idle=0
last_seq=""
while :; do
    read -r cont reason action task seq <<EOF_PROBE
$(probe)
EOF_PROBE
    if [ -n "$last_seq" ]; then
        if [ "$seq" = "$last_seq" ]; then idle=$((idle + 1)); else idle=0; fi
    fi
    [ "$cont" = "yes" ] || finish "$reason"
    if [ "$idle" -ge "$MAX_IDLE" ]; then
        # the plan records the stall, so a daemon or a fleet view stops too
        # (spec/LOOP_ENGINEERING.md 3.4); a refused write is reported, never fatal
        if [ "$task" != "-" ]; then
            python3 "$HERE/ledger.py" --plan "$PLAN" block --task "$task" --json \
                "{\"reason\": \"loop.sh: ${MAX_IDLE} agent runs brought no journal progress\", \"needs\": \"someone checks why the agent made no progress (its exit status, usage limit or permissions)\", \"class\": \"C7\", \"resolver\": \"human\"}" >&2 \
                || echo "loop.sh: could not record the blocker" >&2
        fi
        finish stalled
    fi
    if [ "$i" -ge "$MAX" ]; then
        echo "loop.sh: stopped after $MAX iterations (next: $action $task)" >&2
        exit 5
    fi
    i=$((i + 1))
    echo "loop.sh: iteration $i: $action $task (journal_seq $seq)" >&2
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '%s\n' "$PROMPT"
        exit 0
    fi
    last_seq="$seq"
    # an agent that fails (a usage limit, a crash) is an iteration without
    # progress: the idle budget, not the exit code, decides when to stop
    if [ "$PLACED" -eq 1 ]; then
        set -- # rebuilt from the template each run
        for arg in "${TEMPLATE[@]}"; do
            if [ "$arg" = "{prompt}" ]; then set -- "$@" "$PROMPT"; else set -- "$@" "$arg"; fi
        done
        "$@" || echo "loop.sh: the agent exited $? - continuing" >&2
    else
        "$@" "$PROMPT" || echo "loop.sh: the agent exited $? - continuing" >&2
    fi
done
