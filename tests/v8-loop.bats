#!/usr/bin/env bats
# v8 loop rules the pack owns on the agent side (spec/LOOP_ENGINEERING.md):
# the stall rule (section 3.4) - a lead that gets stall_budget continue
# prompts with no journal progress records a blocker and stops.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
NEXT="$SK/shared/next_action.py"
FIX="$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json"
export PYTHONDONTWRITEBYTECODE=1

flat() { tr '\n' ' ' < "$1" | tr -s ' '; }

setup() {
  WORK="$(cd "$(mktemp -d)" && pwd -P)"
  REPO="$WORK/repo"
  mkdir -p "$REPO/src"
  git -C "$REPO" init -q
  printf '.dwp/\n' > "$REPO/.gitignore"
  printf 'x = 1\n' > "$REPO/src/product.py"
  git -C "$REPO" add -A && git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
}

teardown() { rm -rf "$WORK"; }

# _plan NAME AUTONOMY_JSON -> a v8 plan with that autonomy block ('' = none).
_plan() {
  PLAN="$REPO/.dwp/plans/$1"
  mkdir -p "$PLAN/analysis_results"
  printf '# Goal\n\nloop.\n' > "$PLAN/README.md"
  python3 - "$FIX" "$PLAN/draft.json" "$1" "$2" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = sys.argv[3]
doc['schema'] = 'https://deepworkplan.com/schema/plan-contract/v8.json'
doc['invariants'] = []
doc['scope']['allowed_command_classes'] = ['python3']
doc['scope']['allowed_paths'] = ['src/']
for t in doc['tasks']:
    t['touched_surface'] = ['src/product.py']
    for g in t['gate_intent']:
        g['check'] = 'python3 -c pass'
for c in doc['acceptance']['criteria']:
    c.pop('control', None)
    c['accepted_evidence'] = ['observed']
if sys.argv[4]:
    doc['autonomy'] = json.loads(sys.argv[4])
json.dump(doc, open(sys.argv[2], 'w'), indent=2)
PY
  # the verbatim request a v8 materialize requires (create/v6.md)
  mkdir -p "$PLAN/analysis_results" && printf 'bats fixture request\n' > "$PLAN/analysis_results/HUMAN_NOTE.md"
  run python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  rm -f "$PLAN/draft.json"
  T1="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["tasks"][0]["id"])' "$PLAN/contract.json")"
  (cd "$REPO" && python3 "$LEDGER" --plan "$PLAN" start --task "$T1" >/dev/null)
}

_action() { python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["nudges"]["count"], d["nudges"]["budget"])'; }

@test "the spec states the stall rule and execute follows it" {
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- '### 3.4. The stall rule (agent side)'
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- 'the step answers `stalled`, and the agent MUST record a blocker through the ledger (§3.1: class, resolver, one-line `needs`) and stop'
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- 'No separate stalled state exists: the blocker is the record.'
  flat "$SK/execute/v6.md" | grep -qF -- 'record a blocker (class, resolver, needs) with `ledger.py block` and stop — never spin'
}

@test "the contract's stall_budget sets the count; absent it is 3" {
  _plan PLAN_001_budget '{"stall_budget": 2}'
  [ "$(_action)" = "gate 1 2" ]
  [ "$(_action)" = "stalled 2 2" ]
  _plan PLAN_002_default ''
  [ "$(_action)" = "gate 1 3" ]
  [ "$(_action)" = "gate 2 3" ]
  [ "$(_action)" = "stalled 3 3" ]
}

@test "after the stall the agent's blocker turns the plan blocked and the count stops" {
  _plan PLAN_003_record '{"stall_budget": 1}'
  [ "$(_action)" = "stalled 1 1" ]
  (cd "$REPO" && python3 "$LEDGER" --plan "$PLAN" block --task "$T1" --json '{"reason":"no progress after 1 continue prompt","needs":"the lead reassigns the task","class":"C7","resolver":"lead"}' >/dev/null)
  run python3 "$NEXT" --plan "$PLAN" --nudge --json
  [[ "$output" == *'"action": "blocked"'* ]] || false
  [[ "$output" == *'"resolver": "lead"'* ]] || false
}

@test "leadership is policy in the contract; succession panes are never contract data" {
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- '### 2.1. Leadership policy, not succession'
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- 'It MUST NOT carry panes or a succession list'
  flat "$SK/spec/LOOP_ENGINEERING.md" | grep -qF -- '`appointment: allowed` grants nothing by itself'
  _plan PLAN_004_lead '{"appointment": "allowed", "successor_kinds": ["codex"]}'
  PLAN="$REPO/.dwp/plans/PLAN_005_bad"
  mkdir -p "$PLAN"
  python3 -c '
import json, sys
c = json.load(open(sys.argv[1]))
c.pop("contract_id", None)
c["autonomy"] = {"succession": ["local:w1:p1"]}
json.dump(c, open(sys.argv[2], "w"))' "$REPO/.dwp/plans/PLAN_004_lead/contract.json" "$WORK/bad.json"
  run python3 "$SK/shared/contract_v6.py" validate-contract "$WORK/bad.json"
  [ "$status" -ne 0 ]
  [[ "$output" == *"autonomy"* ]] || false
}
