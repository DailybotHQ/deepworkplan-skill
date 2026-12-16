#!/usr/bin/env bats
# Host loops (guide/loops.md): the next-action step's `loop` verdict and
# the headless driver shared/loop.sh, which stops only on the plan's record.
# Every `[[ ]]` ends in `|| false` (bash 3.2 does not errexit on it).
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
NEXT="$SK/shared/next_action.py"
SCHEMA="$SK/spec/schema/dwp-next-action-v1.schema.json"
FIX="$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json"
export PYTHONDONTWRITEBYTECODE=1

LOOP="$SK/shared/loop.sh"
setup() {
  WORK="$(cd "$(mktemp -d)" && pwd -P)"
  REPO="$WORK/repo"
  DWP="$REPO/.dwp"
  mkdir -p "$REPO/src"
  git -C "$REPO" init -q
  printf '.dwp/\n' > "$REPO/.gitignore"
  printf 'x = 1\n' > "$REPO/src/product.py"
  git -C "$REPO" add -A && git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
}

teardown() {
  rm -rf "$WORK"
  if find "$SK" -name '__pycache__' -o -name '*.pyc' | grep -q .; then
    echo "PACK PURITY VIOLATION: bytecode left inside the shipped pack"
    return 1
  fi
}

# _plan NAME [inv|signoff] -> a two-task v8 plan (T2 depends on T1).
_plan() {
  PLAN="$DWP/plans/$1"
  mkdir -p "$PLAN/analysis_results"
  printf '# Goal\n\nnext.\n' > "$PLAN/README.md"
  python3 - "$FIX" "$PLAN/draft.json" "$1" "${2:-}" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = sys.argv[3]
doc['schema'] = 'https://deepworkplan.com/schema/plan-contract/v8.json'
doc['invariants'] = [{'id': 'INV-x', 'statement': 'x holds'}] if sys.argv[4] == 'inv' else []
doc['scope']['allowed_command_classes'] = ['python3']
doc['scope']['allowed_paths'] = ['src/']
for t in doc['tasks']:
    t['touched_surface'] = ['src/product.py']
    for g in t['gate_intent']:
        g['check'] = 'python3 -c pass'
for c in doc['acceptance']['criteria']:
    c.pop('control', None)
    c['accepted_evidence'] = ['observed']
import os
if os.environ.get('STALL_BUDGET'):
    doc['autonomy'] = {'stall_budget': int(os.environ['STALL_BUDGET'])}
if sys.argv[4] == 'signoff':
    first = doc['tasks'][0]['gate_intent'][0]['criterion']
    for c in doc['acceptance']['criteria']:
        if c['id'] == first:
            c['accepted_evidence'] = ['asserted']
json.dump(doc, open(sys.argv[2], 'w'), indent=2)
PY
  # the verbatim request a v8 materialize requires (create/v6.md)
  mkdir -p "$PLAN/analysis_results" && printf 'bats fixture request\n' > "$PLAN/analysis_results/HUMAN_NOTE.md"
  run python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  rm -f "$PLAN/draft.json"
  read -r T1 AC1 T2 AC2 <<< "$(python3 -c 'import json,sys; t=json.load(open(sys.argv[1]))["tasks"]; print(t[0]["id"], t[0]["gate_intent"][0]["criterion"], t[1]["id"], t[1]["gate_intent"][0]["criterion"])' "$PLAN/contract.json")"
}

_ledger() { (cd "$REPO" && python3 "$LEDGER" --plan "$PLAN" "$@"); }

# _na EXPR -> evaluates EXPR over `d`, the --json document.
_na() {
  python3 "$NEXT" --plan "$PLAN" --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
print(eval(sys.argv[1]))' "$1"
}

# _agent FILE MODE -> a fake headless agent: `work` does the step's action
# through the ledger (as a real agent would), `idle` does nothing, `fail`
# exits 1. It records every prompt it was given.
_agent() {
  cat > "$1" <<SH
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "\$*" >> "$WORK/prompts.log"
[ "$2" = idle ] && exit 0
[ "$2" = fail ] && exit 1
cd "$REPO"
read -r action task <<< "\$(python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["task"])')"
case "\$action" in
  start) python3 "$LEDGER" --plan "$PLAN" start --task "\$task" >/dev/null ;;
  gate)
    for c in \$(python3 "$NEXT" --plan "$PLAN" --json | python3 -c 'import json,sys; print(" ".join(c["id"] for c in json.load(sys.stdin)["criteria"]))'); do
      python3 "$LEDGER" --plan "$PLAN" gate --task "\$task" --criterion "\$c" --json '"python3 -c pass"' >/dev/null
    done ;;
  done)
    # the Final Review leaves its record (unless the mode skips it)
    [ "$2" = noreview ] || printf '# Security review\n\nNo unresolved critical findings.\n' > "$PLAN/analysis_results/SECURITY_REVIEW.md" ;;
esac
SH
  chmod +x "$1"
}

@test "the verdict: continue while an agent can act, stop with the action's name otherwise" {
  _plan PLAN_001_verdict
  [ "$(_na '(d["action"], d["loop"])')" = "('start', {'continue': True, 'reason': None})" ]
  run python3 "$NEXT" --plan "$PLAN"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = "loop: continue" ]
  _ledger start --task "$T1" >/dev/null
  _ledger block --task "$T1" --json '{"reason":"r","needs":"the developer signs in","class":"C2"}' >/dev/null
  [ "$(_na 'd["loop"]')" = "{'continue': False, 'reason': 'blocked'}" ]
  run python3 "$NEXT" --plan "$PLAN"
  [ "${lines[${#lines[@]}-1]}" = "loop: stop (blocked)" ]
  _ledger unblock --task "$T1" --note ok >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  _ledger start --task "$T2" >/dev/null
  _ledger gate --task "$T2" --criterion "$AC2" --json '"python3 -c pass"' >/dev/null
  [ "$(_na 'd["loop"]')" = "{'continue': False, 'reason': 'done'}" ]
}

@test "a nudged loop that brings no progress stops as stalled" {
  _plan PLAN_002_stall
  for _ in 1 2; do python3 "$NEXT" --plan "$PLAN" --nudge --json >/dev/null; done
  run python3 "$NEXT" --plan "$PLAN" --nudge
  [ "${lines[0]}" = "stalled $T1" ]
  [ "${lines[${#lines[@]}-1]}" = "loop: stop (stalled)" ]
}

@test "the schema allows the verdict and only a consistent one" {
  python3 -c 'import jsonschema' 2>/dev/null || skip "jsonschema is not installed"
  _plan PLAN_003_schema
  python3 "$NEXT" --plan "$PLAN" --json > "$WORK/na.json"
  python3 - "$SCHEMA" "$WORK/na.json" <<'PY'
import json, sys, jsonschema
schema, doc = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
jsonschema.validate(doc, schema)
doc['loop'] = {'continue': False, 'reason': 'start'}
try:
    jsonschema.validate(doc, schema)
except jsonschema.ValidationError:
    pass
else:
    raise SystemExit('a stop reason outside the stop actions passed')
PY
}

@test "loop.sh drives a headless agent to done and exits 0" {
  _plan PLAN_004_driver
  _agent "$WORK/agent" work
  run bash "$LOOP" --plan "$PLAN" -- "$WORK/agent" --print
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(_na 'd["action"]')" = "done" ]
  [ "$(_na 'd["final_review"]')" = "recorded" ]
  # one run per action: start T1, gate T1, start T2, gate T2, then the
  # owed Final Review (every task closed is not the plan finished)
  [ "$(wc -l < "$WORK/prompts.log" | tr -d ' ')" -eq 5 ]
  grep -q "its Final Review is owed" "$WORK/prompts.log"
  # the prompt is appended last, after the agent's own arguments, unchanged
  grep -q "^--print Continue the Deep Work Plan $PLAN in this checkout: run the plan tool's next-action step" "$WORK/prompts.log"
  [[ "$output" == *"plan complete"* ]] || false
}

@test "loop.sh never reports a v8 plan complete while its Final Review is owed (7)" {
  _plan PLAN_004_owed
  _agent "$WORK/agent" noreview
  run bash "$LOOP" --plan "$PLAN" -- "$WORK/agent"
  [ "$status" -eq 7 ] || { echo "$output"; false; }
  [[ "$output" == *"Final Review is still owed"* ]] || false
  [[ "$output" != *"plan complete"* ]] || false
  # exactly one Final Review run, then the driver stops and says why
  [ "$(grep -c "its Final Review is owed" "$WORK/prompts.log")" -eq 1 ]
  [ "$(_na 'd["final_review"]')" = "owed" ]
  python3 "$NEXT" --plan "$PLAN" | grep -q "final review: owed"
  # a review that still reports an unresolved critical finding is owed too
  printf '# Security review\n\nUnresolved critical finding: token logged.\n' > "$PLAN/analysis_results/SECURITY_REVIEW.md"
  [ "$(_na 'd["final_review"]')" = "owed" ]
  printf '# Security review\n\nNo unresolved critical findings.\n' > "$PLAN/analysis_results/SECURITY_REVIEW.md"
  [ "$(_na '(d["action"], d["final_review"], d["needs"])')" = "('done', 'recorded', None)" ]
}

@test "loop.sh stops on a blocker (3) without starting the agent" {
  _plan PLAN_005_blocked
  _ledger start --task "$T1" >/dev/null
  _ledger block --task "$T1" --json '{"reason":"r","needs":"a key","class":"C2"}' >/dev/null
  _agent "$WORK/agent" work
  run bash "$LOOP" --plan "$PLAN" -- "$WORK/agent"
  [ "$status" -eq 3 ]
  [ ! -e "$WORK/prompts.log" ]
}

@test "loop.sh stops an idle or failing agent at the idle budget (4), records it, and caps iterations (5)" {
  _plan PLAN_006_idle
  _agent "$WORK/idle" idle
  run bash "$LOOP" --plan "$PLAN" --max-idle 2 -- "$WORK/idle"
  [ "$status" -eq 4 ]
  [ "$(wc -l < "$WORK/prompts.log" | tr -d ' ')" -eq 2 ]
  # the stall is on the record: the next probe (or a daemon) reads blocked
  [ "$(_na '(d["action"], d["task"], d["blocker"]["class"], d["loop"]["reason"])')" = "('blocked', '$T1', 'C7', 'blocked')" ]
  rm -f "$WORK/prompts.log"
  _plan PLAN_006_fail
  _agent "$WORK/fail" fail
  run bash "$LOOP" --plan "$PLAN" --max-idle 2 -- "$WORK/fail"
  [ "$status" -eq 4 ]
  [[ "$output" == *"the agent exited 1"* ]] || false
  _plan PLAN_006_cap
  _agent "$WORK/agent" work
  run bash "$LOOP" --plan "$PLAN" --max 1 -- "$WORK/agent"
  [ "$status" -eq 5 ]
}

@test "loop.sh refuses bad usage (2) and --dry-run only prints the prompt" {
  _plan PLAN_007_usage
  run bash "$LOOP" --plan "$PLAN"
  [ "$status" -eq 2 ]
  run bash "$LOOP" --plan "$WORK/nope" -- true
  [ "$status" -eq 2 ]
  run bash "$LOOP" --plan "$PLAN" --max 0 -- true
  [ "$status" -eq 2 ]
  run bash "$LOOP" --plan "$PLAN" --max x -- true
  [ "$status" -eq 2 ]
  run bash "$LOOP" --plan "$PLAN" --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"until it prints loop: stop. On loop: stop (done), finish with the execute flow's Completion section"* ]] || false
  [ "$(_na 'd["action"]')" = "start" ]
}

@test "the router, execute and the guide name the host loops and the stop verdict" {
  tr '\n' ' ' < "$SK/SKILL.md" | tr -s ' ' | grep -qF 'a host loop (`/loop`, `/goal`) ends on `loop: stop` (`guide/loops.md`)'
  tr '\n' ' ' < "$SK/execute/v6.md" | tr -s ' ' | grep -qF '`loop: stop` ends the host loop'
  grep -qF 'next-action step (`next_action.py --nudge`)' "$SK/guide/loops.md"
  for s in 'Claude Code' '`/loop`' 'Codex CLI' '`/goal`' 'shared/loop.sh' 'herdr-peers autopilot' 'claude -p' 'codex exec' 'gemini -p' 'cursor-agent -p' 'ak run claude --pick --' 'Authority does not grow with a loop'; do
    grep -qF -- "$s" "$SK/guide/loops.md" || { echo "missing: $s"; false; }
  done
}

@test "loop.sh puts the prompt at {prompt}, so options with several values never swallow it" {
  _plan PLAN_008_placeholder
  _agent "$WORK/agent" idle
  run bash "$LOOP" --plan "$PLAN" --max 1 -- "$WORK/agent" -p {prompt} --tools "A,B"
  [ "$status" -eq 5 ]
  grep -q "^-p Continue the Deep Work Plan $PLAN .* record the blocker in the plan state. Then stop. --tools A,B$" "$WORK/prompts.log"
}

@test "loop.sh routes an idle stall on a pending handoff to the lead" {
  _plan PLAN_009_handoff_idle
  _ledger start --task "$T1" >/dev/null
  mkdir -p "$PLAN/analysis_results/handoff"
  printf '{"task":"%s","reason":"usage_limit","from":{"pane":"w1:p2"}}' "$T1" \
    > "$PLAN/analysis_results/handoff/20261202T000000000000Z-$T1.json"
  _agent "$WORK/idle" idle
  run bash "$LOOP" --plan "$PLAN" --max-idle 2 -- "$WORK/idle"
  [ "$status" -eq 4 ]
  [ "$(_na '(d["action"], d["blocker"]["resolver"], d["needs"])')" = "('blocked', 'lead', 'another pane accepts the pending handoff')" ]
}

@test "loop.sh's idle budget defaults to the plan's autonomy.stall_budget" {
  STALL_BUDGET=5 _plan PLAN_010_budget
  _agent "$WORK/idle" idle
  run bash "$LOOP" --plan "$PLAN" -- "$WORK/idle"
  [ "$status" -eq 4 ]
  [ "$(wc -l < "$WORK/prompts.log" | tr -d ' ')" -eq 5 ]
}

@test "outside Herdr each loop.sh run is its own session, so the next run accepts the last one's handoff" {
  _plan PLAN_011_session
  _ledger start --task "$T1" >/dev/null
  cat > "$WORK/sess" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$DWP_LOOP_SESSION" >> "$WORK/sessions.log"
SH
  chmod +x "$WORK/sess"
  run env -u HERDR_PANE_ID bash "$LOOP" --plan "$PLAN" --max 2 --max-idle 9 -- "$WORK/sess"
  [ "$status" -eq 5 ]
  [ "$(sort -u "$WORK/sessions.log" | wc -l | tr -d ' ')" -eq 2 ]
  grep -qE '^loop:[0-9]+-1$' "$WORK/sessions.log"
  # swarm.py takes the session as the caller's pane
  [ "$(cd "$SK/shared" && DWP_LOOP_SESSION='loop:7-2' HERDR_PANE_ID= python3 -c 'import swarm; print(swarm.caller_pane())')" = "loop:7-2" ]
}
