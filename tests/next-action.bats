#!/usr/bin/env bats
# The next-action step (spec/PLAN_STATE.md section 10): shared/next_action.py
# names exactly one action for a nudged agent - start, gate, complete,
# accept_handoff, blocked, done or unknown - with ids, the contract's exact
# gate commands and needs only; read-only and bounded.
# Every `[[ ]]` ends in `|| false` (bash 3.2 does not errexit on it).
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
NEXT="$SK/shared/next_action.py"
SCHEMA="$SK/spec/schema/dwp-next-action-v1.schema.json"
FIX="$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json"
export PYTHONDONTWRITEBYTECODE=1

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
doc['invariants'] = ([{'id': 'INV-x', 'statement': 'x holds'}] if sys.argv[4] == 'inv' else
                     [{'id': 'INV-x', 'statement': 'x holds'}, {'id': 'INV-y', 'statement': 'y holds'}]
                     if sys.argv[4] == 'inv2' else [])
doc['scope']['allowed_command_classes'] = ['python3']
doc['scope']['allowed_paths'] = ['src/']
for t in doc['tasks']:
    t['touched_surface'] = ['src/product.py']
    for g in t['gate_intent']:
        g['check'] = 'python3 -c pass'
for c in doc['acceptance']['criteria']:
    c.pop('control', None)
    c['accepted_evidence'] = ['observed']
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

@test "a fresh plan says start the first task, with its gate command" {
  _plan PLAN_001_fresh
  [ "$(_na 'd["action"]')" = "start" ]
  [ "$(_na 'd["task"]')" = "$T1" ]
  [ "$(_na 'd["criteria"][0]["check"]')" = "python3 -c pass" ]
  [ "$(_na 'd["criteria"][0]["signoff"]')" = "False" ]
  run python3 "$NEXT" --plan "$PLAN"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "start $T1" ]] || false
  [[ "$output" == *"ledger.py start --task $T1"* ]] || false
}

@test "a started task short of evidence says gate; after the gate the next task starts" {
  _plan PLAN_002_gate
  _ledger start --task "$T1" >/dev/null
  [ "$(_na 'd["action"]')" = "gate" ]
  [ "$(_na 'd["criteria"][0]["id"]')" = "$AC1" ]
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  [ "$(_na '(d["action"], d["task"])')" = "('start', '$T2')" ]
}

@test "satisfied criteria with an invariant not evaluated since the start say complete" {
  _plan PLAN_003_complete inv
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  [ "$(_na '(d["action"], d["task"])')" = "('complete', '$T1')" ]
  _ledger append --type observation --json '{"statement":"INV-x: pass","trust":"asserted"}' >/dev/null
  [ "$(_na '(d["action"], d["task"])')" = "('start', '$T2')" ]
}

@test "blocked, pending handoff and done each name their own action" {
  _plan PLAN_004_states
  _ledger start --task "$T1" >/dev/null
  _ledger block --task "$T1" --json '{"reason":"r","needs":"the developer signs in","class":"C2"}' >/dev/null
  [ "$(_na '(d["action"], d["needs"], d["blocker"]["resolver"])')" = "('blocked', 'the developer signs in', 'human')" ]
  _ledger unblock --task "$T1" --note ok >/dev/null
  mkdir -p "$PLAN/analysis_results/handoff"
  printf '{"task":"%s","reason":"usage_limit","from":{"pane":"w1:p2"}}' "$T1" \
    > "$PLAN/analysis_results/handoff/20261202T000000000000Z-$T1.json"
  [ "$(_na '(d["action"], d["handoff"]["from_pane"])')" = "('accept_handoff', 'w1:p2')" ]
  printf '{}' > "$PLAN/analysis_results/handoff/20261202T000000000000Z-$T1.accepted.json"
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  _ledger start --task "$T2" >/dev/null
  _ledger gate --task "$T2" --criterion "$AC2" --json '"python3 -c pass"' >/dev/null
  [ "$(_na 'd["action"]')" = "done" ]
}

@test "a criterion only a human can close is flagged, and waiting on it alone is blocked" {
  _plan PLAN_005_signoff signoff
  [ "$(_na '(d["action"], d["criteria"][0]["signoff"], d["criteria"][0]["evidence"])')" = "('start', True, ['asserted'])" ]
  run python3 "$NEXT" --plan "$PLAN"
  [[ "$output" == *"$AC1: human sign-off (asserted)"* ]] || false
  _ledger start --task "$T1" >/dev/null
  run python3 "$NEXT" --plan "$PLAN"
  [[ "${lines[0]}" == "blocked $T1" ]] || false
  [[ "$output" == *"needs C1 (human): sign-off: $AC1"* ]] || false
}

@test "a plan without a contract is unknown (use the resume flow); a completed one is done" {
  mkdir -p "$DWP/plans/PLAN_legacy" "$DWP/plans/PLAN_old_done"
  printf '# P\n\n- [ ] one\n' > "$DWP/plans/PLAN_legacy/README.md"
  printf '# P\n\n- [x] one\n' > "$DWP/plans/PLAN_old_done/README.md"
  PLAN="$DWP/plans/PLAN_legacy"
  [ "$(_na 'd["action"]')" = "unknown" ]
  [[ "$(_na 'd["error"]')" == *"use the resume flow"* ]] || false
  PLAN="$DWP/plans/PLAN_old_done"
  [ "$(_na 'd["action"]')" = "done" ]
}

@test "the step writes nothing, conforms to its schema, and exits 2 on a missing plan" {
  _plan PLAN_006_quiet
  _ledger start --task "$T1" >/dev/null
  before="$(cd "$DWP" && find . -type f -exec shasum {} + | sort; find . | sort)"
  python3 "$NEXT" --plan "$PLAN" --json > "$WORK/out.json"
  python3 "$NEXT" --plan "$PLAN" >/dev/null
  after="$(cd "$DWP" && find . -type f -exec shasum {} + | sort; find . | sort)"
  [ "$before" = "$after" ]
  python3 - "$SCHEMA" "$WORK/out.json" <<'PY'
import json, sys
schema = json.load(open(sys.argv[1]))
doc = json.load(open(sys.argv[2]))
assert doc['schema'] == schema['properties']['schema']['const']
assert set(schema['required']) <= set(doc) <= set(schema['properties']), set(doc)
assert doc['action'] in schema['properties']['action']['enum']
for c in doc['criteria']:
    assert set(c) == set(schema['properties']['criteria']['items']['required'])
try:
    import jsonschema
except ImportError:
    sys.exit(0)
jsonschema.validate(doc, schema)
PY
  run python3 "$NEXT" --plan "$DWP/plans/PLAN_nope"
  [ "$status" -eq 2 ]
}

@test "execute and the spec name the next-action step" {
  tr '\n' ' ' < "$SK/execute/v6.md" | tr -s ' ' | grep -qF -- '**Continuing mid-plan (the next-action step).**'
  tr '\n' ' ' < "$SK/spec/PLAN_STATE.md" | tr -s ' ' | grep -qF -- '"The plan tool'"'"'s next-action step" is `shared/next_action.py --plan <plan-dir> [--json]`'
}

@test "--nudge counts continue prompts at the same journal_seq and answers stalled at the budget" {
  _plan PLAN_007_stall
  _ledger start --task "$T1" >/dev/null
  run python3 "$NEXT" --plan "$PLAN" --nudge --json
  [[ "$output" == *'"action": "gate"'* ]] || false
  [[ "$output" == *'"count": 1'* ]] || false
  python3 "$NEXT" --plan "$PLAN" --nudge >/dev/null
  run python3 "$NEXT" --plan "$PLAN" --nudge
  [[ "${lines[0]}" == "stalled $T1" ]] || false
  [[ "$output" == *"ledger.py block --task $T1, then stop"* ]] || false
  # journal progress resets the count
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  run python3 "$NEXT" --plan "$PLAN" --nudge --json
  [[ "$output" == *'"count": 1'* ]] || false
  [[ "$output" == *'"action": "start"'* ]] || false
  # the counter is the only file --nudge writes, 0600
  [ "$(stat -c '%a' "$PLAN/analysis_results/loop-nudges.json" 2>/dev/null || stat -f '%Lp' "$PLAN/analysis_results/loop-nudges.json")" = "600" ]
}

@test "--nudge never stalls a plan that is done or already blocked" {
  _plan PLAN_008_blocked
  _ledger start --task "$T1" >/dev/null
  _ledger block --task "$T1" --json '{"reason":"r","needs":"n","class":"C1"}' >/dev/null
  for i in 1 2 3 4; do python3 "$NEXT" --plan "$PLAN" --nudge >/dev/null; done
  [ "$(python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["action"])')" = "blocked" ]
  [ ! -e "$PLAN/analysis_results/loop-nudges.json" ]
}

@test "review fixes: a long check is withheld, never clipped; an unapproved plan is blocked; a failed count never crashes" {
  _plan PLAN_009_fixes
  # approval no longer cites the live contract -> blocked on the human
  python3 - "$PLAN/journal.ndjson" <<'PY'
import json, sys
lines = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
for e in lines:
    if e.get('type') == 'approval':
        e['contract_id'] = '0' * 64
open(sys.argv[1], 'w').write(''.join(json.dumps(e) + '\n' for e in lines))
PY
  [ "$(_na '(d["action"], d["needs"], d["blocker"]["class"])')" = "('blocked', 'approval of the live contract', 'C1')" ]
  # a check over 1000 characters
  python3 - "$SK/shared" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import next_action
class L:
    @staticmethod
    def criterion_states(c, e, t):
        return [{'criterion': 'AC-1', 'satisfied': False}]
contract = {'acceptance': {'criteria': [{'id': 'AC-1', 'accepted_evidence': ['observed']}]},
            'tasks': [{'id': 'T-1', 'gate_intent': [{'criterion': 'AC-1', 'check': 'x' * 1001}]}]}
out = next_action._criteria(contract, [], 'T-1', L, lambda e: False)
assert out[0]['check'] is None and out[0]['truncated'] is True, out
PY
}

@test "review fixes: imported+asserted evidence is a sign-off in both helpers; an unwritable counter still answers" {
  run python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import plan_status as p; print(p.signoff_only(["imported","asserted"]), p.signoff_only(["imported"]), p.signoff_only(["observed","asserted"]), p.signoff_only(["asserted"]))' "$SK/shared"
  [ "$output" = "True False False True" ]
  _plan PLAN_010_ro
  _ledger start --task "$T1" >/dev/null
  chmod 0500 "$PLAN/analysis_results"
  run python3 "$NEXT" --plan "$PLAN" --nudge --json
  chmod 0700 "$PLAN/analysis_results"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"action": "gate"'* ]] || false
  [[ "$output" != *'"nudges"'* ]] || false
}

@test "--nudge counts a pending handoff: only its writer, which may not accept it, reaches the budget" {
  _plan PLAN_090_handoff_nudge
  _ledger start --task "$T1" >/dev/null
  mkdir -p "$PLAN/analysis_results/handoff"
  printf '{"task":"%s","reason":"usage_limit","from":{"pane":"w1:p2"}}' "$T1" \
    > "$PLAN/analysis_results/handoff/20261202T000000000000Z-$T1.json"
  for _ in 1 2; do python3 "$NEXT" --plan "$PLAN" --nudge --json >/dev/null; done
  [ "$(python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["handoff"]["from_pane"], d["loop"]["reason"])')" = "stalled w1:p2 stalled" ]
}

@test "an invariant whose latest evaluation failed says what to fix before complete" {
  _plan PLAN_091_inv_fail inv
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  _ledger append --type observation --json '{"statement":"INV-x: fail: broke it","trust":"asserted"}' >/dev/null
  [ "$(_na '(d["action"], d["needs"].startswith("INV-x failed (seq "), d["needs"].endswith("fix the violation, then record a fresh evaluation"))')" = "('complete', True, True)" ]
  run python3 "$NEXT" --plan "$PLAN"
  [[ "$output" == *"fix the violation, then record a fresh evaluation"* ]] || false
}

@test "complete names an invariant that was never evaluated, or evaluated only before the start" {
  _plan PLAN_094_owed_needs inv
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  # never evaluated: needs names what is owed - a consumer that reads only
  # needs does not call `complete` blind
  [ "$(_na '(d["action"], d["needs"])')" = "('complete', 'INV-x never evaluated: record each evaluation at or after the task start')" ]
  run python3 "$NEXT" --plan "$PLAN"
  [[ "$output" == *"INV-x never evaluated: record each evaluation at or after the task start"* ]] || false
  [[ "$output" == *"ledger.py complete --task $T1"* ]] || false
  # the blind call is refused (recorded), never closed
  run _ledger complete --task "$T1"
  [ "$status" -eq 4 ]
  _ledger append --type observation --json '{"statement":"INV-x: pass","trust":"asserted"}' >/dev/null
  _ledger complete --task "$T1" >/dev/null
  # evaluated, but before T2 started: still owed for T2
  _ledger start --task "$T2" >/dev/null
  _ledger gate --task "$T2" --criterion "$AC2" --json '"python3 -c pass"' >/dev/null
  [ "$(_na '(d["action"], d["task"], d["needs"].startswith("INV-x last evaluated at seq "), d["needs"].endswith("record each evaluation at or after the task start"))')" = "('complete', '$T2', True, True)" ]
  _ledger append --type observation --json '{"statement":"INV-x: pass","trust":"asserted"}' >/dev/null
  # every task closed: the v8 plan still owes its Final Review
  [ "$(_na '(d["action"], d["final_review"], d["needs"].startswith("Final Review owed: "))')" = "('done', 'owed', True)" ]
  printf '# Security review\n\nNo unresolved critical findings.\n' > "$PLAN/analysis_results/SECURITY_REVIEW.md"
  [ "$(_na '(d["action"], d["final_review"], d["needs"])')" = "('done', 'recorded', None)" ]
}

@test "a v8 plan never reads done while its completion check is owed (invariants since the start)" {
  _plan PLAN_092_owed inv
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  _ledger start --task "$T2" >/dev/null
  _ledger gate --task "$T2" --criterion "$AC2" --json '"python3 -c pass"' >/dev/null
  # every criterion is satisfied, but no invariant was ever evaluated
  [ "$(_na '(d["action"], d["loop"]["continue"])')" = "('complete', True)" ]
  run python3 "$SK/shared/plan_status.py" --dwp "$DWP" --plan "$(basename "$PLAN")" --json
  [ "$(printf '%s' "$output" | python3 -c 'import json,sys; p=json.load(sys.stdin)["plans"][0]; print(p["state"], p["final"])')" = "in_progress False" ]
  _ledger append --type observation --json '{"statement":"INV-x: pass","trust":"asserted"}' >/dev/null
  [ "$(_na 'd["action"]')" = "done" ]
}

@test "a failing gate retried on every prompt is not progress: the loop stalls" {
  _plan PLAN_093_retry
  _ledger start --task "$T1" >/dev/null
  for _ in 1 2; do
    python3 "$NEXT" --plan "$PLAN" --nudge --json >/dev/null
    _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c \"raise SystemExit(1)\""' >/dev/null 2>&1 || true
  done
  [ "$(python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["loop"]["reason"])')" = "stalled stalled" ]
}

@test "settling part of an owed closure is progress: one of two invariants recorded changes the fingerprint" {
  _plan PLAN_095_partial inv2
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  for _ in 1 2; do python3 "$NEXT" --plan "$PLAN" --nudge --json >/dev/null; done
  before="$(_na 'd["progress"]')"
  _ledger append --type observation --json '{"statement":"INV-x: pass","trust":"asserted"}' >/dev/null
  # still owed (INV-y), still not completed - yet the fingerprint moved, so
  # the next nudge starts a fresh count instead of answering stalled
  [ "$(_na '(d["action"], d["task"])')" = "('complete', '$T1')" ]
  [ "$(_na 'd["progress"]')" != "$before" ]
  [ "$(python3 "$NEXT" --plan "$PLAN" --nudge --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["nudges"]["count"])')" = "complete 1" ]
}

@test "each open delegation is its own owed item: closing one of two moves the fingerprint" {
  _plan PLAN_096_delegations
  _ledger start --task "$T1" >/dev/null
  _ledger gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
  # delegation records as the ledger's delegate writer appends them
  _deleg() {
    python3 - "$PLAN/journal.ndjson" "$T1" "$1" "$2" <<'PY'
import json, sys
path, task, did, state = sys.argv[1:5]
events = [json.loads(l) for l in open(path) if l.strip()]
base = {k: events[-1][k] for k in ('schema', 'plan', 'contract_id')}
seq = max(e['seq'] for e in events) + 1
events.append(dict(base, type='delegation', seq=seq, ts='2026-12-02T00:00:%02dZ' % (seq % 60),
                   actor={'kind': 'agent', 'identity': 'lead'}, task=task,
                   delegation_id=did, state=state, transport='herdr', kind='codex',
                   target='local:w2:p1'))
open(path, 'w').write(''.join(json.dumps(e) + '\n' for e in events))
PY
  }
  _deleg d1 launched; _deleg d2 launched
  [ "$(_na '(d["action"], d["needs"])')" = "('complete', 'delegation still open: d1; delegation still open: d2: close or settle them first')" ]
  before="$(_na 'd["progress"]')"
  _deleg d1 completed
  [ "$(_na '(d["action"], d["needs"])')" = "('complete', 'delegation still open: d2: close or settle them first')" ]
  [ "$(_na 'd["progress"]')" != "$before" ]
}
