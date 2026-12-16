#!/usr/bin/env bash
# loop.sh - run a Deep Work Plan to the end with any headless agent CLI.
#
# Usage:
#   loop.sh --plan PLAN_DIR [--max N] [--max-idle N] [--dry-run] -- AGENT_COMMAND...
#   (--max-idle defaults to the plan's autonomy.stall_budget, else 3)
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
#   loop.sh --plan .dwp/plans/PLAN_007_x -- agy -p {prompt}
#   loop.sh --plan .dwp/plans/PLAN_007_x -- ak run claude --pick --
#
# The stop decision is the plan's, never the agent's: the loop ends when the
# next-action step reports done, blocked, stalled or unknown
# (guide/loops.md). The driver adds no permission flag: the agent runs with
# exactly the authority its command line and the plan's contract grant.
#
# Exit codes: 0 done . 2 usage . 3 blocked (needs someone; see the plan) .
# 4 stalled (no plan progress for --max-idle runs - recorded as a C7
# blocker on the plan's next task - or the step said so) .
# 5 --max iterations reached . 6 unknown (use the resume flow) .
# 7 every task closed but the Final Review is still owed after the
# Final Review run (a v8 plan's final_review stays owed).
#
# A v8 plan whose tasks are all closed is complete only once its Final
# Review is recorded: on `done` with final_review owed the driver runs the
# agent once more with the Final Review prompt, then asks again.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLAN=""
MAX=25
MAX_IDLE=""
DRY_RUN=0

usage() {
    sed -n '2,36p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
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
if [ -z "$MAX_IDLE" ] && [ -n "$PLAN" ] && [ -d "$PLAN" ]; then
    # default: the plan's own autonomy.stall_budget (3 when it sets none)
    MAX_IDLE="$(python3 -c 'import sys; sys.dont_write_bytecode = True; sys.path.insert(0, sys.argv[1]); import next_action; print(next_action._stall_budget(sys.argv[2]))' "$HERE" "$PLAN" 2>/dev/null || echo 3)"
fi
MAX_IDLE="${MAX_IDLE:-3}"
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

FINAL_PROMPT="Every task of the Deep Work Plan ${PLAN} is closed but its Final Review is owed (next_action.py prints final review: owed). Run the execute flow's Completion section now: receipt, export, and the Final Review (security pass with the required local review written to analysis_results/SECURITY_REVIEW.md, final-state validation, skills and documentation reconciliation). If a critical finding cannot be fixed, record it unresolved and stop."
PROMPT="Continue the Deep Work Plan ${PLAN} in this checkout: run the plan tool's next-action step (next_action.py --nudge) and do the action it prints, then run it again, until it prints loop: stop. On loop: stop (done), finish with the execute flow's Completion section (receipt, export, Final Review) if it has not run yet. If only the developer can unblock it, record the blocker in the plan state. Then stop."

# One read of the next-action step: "<continue> <reason> <action> <task> <progress> <final_review>"
probe() {
    python3 "$HERE/next_action.py" --plan "$PLAN" --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
loop = d.get("loop") or {}
print("%s %s %s %s %s %s" % (
    "yes" if loop.get("continue") else "no",
    loop.get("reason") or "-", d.get("action") or "-",
    d.get("task") or "-",
    (d.get("progress") or str(d.get("journal_seq"))).replace(" ", "_"),
    d.get("final_review") or "-"))'
}

finish() {  # finish <reason>
    case "$1" in
        done) echo "loop.sh: plan complete" >&2; exit 0 ;;
        blocked) echo "loop.sh: blocked - see the plan's blocker (status or next_action.py)" >&2; exit 3 ;;
        stalled) echo "loop.sh: stalled - no plan progress" >&2; exit 4 ;;
        *) echo "loop.sh: the records need the resume flow ($1)" >&2; exit 6 ;;
    esac
}

i=0
idle=0
last_progress=""
final_runs=0
while :; do
    read -r cont reason action task progress final <<EOF_PROBE
$(probe)
EOF_PROBE
    if [ -n "$last_progress" ]; then
        if [ "$progress" = "$last_progress" ]; then idle=$((idle + 1)); else idle=0; fi
    fi
    RUN_PROMPT="$PROMPT"
    if [ "$cont" != "yes" ] && [ "$reason" = "done" ] && [ "$final" = "owed" ]; then
        # every task closed, the Final Review not recorded: run it once,
        # never report the plan complete without it
        if [ "$final_runs" -ge 1 ]; then
            echo "loop.sh: every task is closed but the Final Review is still owed - see next_action.py" >&2
            exit 7
        fi
        final_runs=$((final_runs + 1))
        RUN_PROMPT="$FINAL_PROMPT"
    else
        [ "$cont" = "yes" ] || finish "$reason"
    fi
    if [ "$idle" -ge "$MAX_IDLE" ]; then
        # the plan records the stall, so a daemon or a fleet view stops too
        # (spec/LOOP_ENGINEERING.md 3.4); a refused write is reported, never fatal
        if [ "$task" != "-" ]; then
            # a pending handoff waits on another pane: the lead routes it
            if [ "$action" = "accept_handoff" ]; then
                resolver="lead"
                needs="another pane accepts the pending handoff"
            else
                resolver="human"
                needs="someone checks why the agent made no progress (its exit status, usage limit or permissions)"
            fi
            python3 "$HERE/ledger.py" --plan "$PLAN" block --task "$task" --json \
                "{\"reason\": \"loop.sh: ${MAX_IDLE} agent runs brought no plan progress\", \"needs\": \"${needs}\", \"class\": \"C7\", \"resolver\": \"${resolver}\"}" >&2 \
                || echo "loop.sh: could not record the blocker" >&2
        fi
        finish stalled
    fi
    if [ "$i" -ge "$MAX" ]; then
        echo "loop.sh: stopped after $MAX iterations (next: $action $task)" >&2
        exit 5
    fi
    i=$((i + 1))
    echo "loop.sh: iteration $i: $action $task" >&2
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '%s\n' "$RUN_PROMPT"
        exit 0
    fi
    last_progress="$progress"
    # an agent that fails (a usage limit, a crash) is an iteration without
    # progress: the idle budget, not the exit code, decides when to stop
    # one session id per run: outside Herdr it stands in for the pane, so a
    # handoff this run writes can be accepted by the next (shared/swarm.py)
    DWP_LOOP_SESSION="loop:$$-$i"
    export DWP_LOOP_SESSION
    if [ "$PLACED" -eq 1 ]; then
        set -- # rebuilt from the template each run
        for arg in "${TEMPLATE[@]}"; do
            if [ "$arg" = "{prompt}" ]; then set -- "$@" "$RUN_PROMPT"; else set -- "$@" "$arg"; fi
        done
        "$@" || echo "loop.sh: the agent exited $? - continuing" >&2
    else
        "$@" "$RUN_PROMPT" || echo "loop.sh: the agent exited $? - continuing" >&2
    fi
done
