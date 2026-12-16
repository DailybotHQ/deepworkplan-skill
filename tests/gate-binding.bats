#!/usr/bin/env bash
# Gate binding (D1): observed evidence is recorded only for the check the
# contract declares for a criterion. `ledger.py gate` refuses any other
# command — even one inside scope.allowed_command_classes such as
# `python3 -c pass` — and records nothing; whitespace-only differences from
# the declared check are the same check (shell words are compared). Only
# observed runs are judged: a human sign-off (trust asserted) is not one. A journal that already carries a
# gate_run for an undeclared command (written before the runner enforced the
# binding, or by hand) fails conformance by seq and is listed by the
# compliance audit.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
CONF="$SK/verify/conformance.sh"
AUDIT="$SK/verify/compliance_audit.py"
FIXTURE="$REPO_ROOT/tests/fixtures/v6/contract-minimal.json"
TASK='T-publish-schemas'
AC='AC-valid-contract-shape'
CHECK='python3 scripts/check-schema-contract.py'

export PYTHONDONTWRITEBYTECODE=1

setup() {
  TEST_REPO="$(cd "$(mktemp -d)" && pwd -P)"
  PLAN="$TEST_REPO/.dwp/plans/PLAN_gate_binding"
  mkdir -p "$PLAN/analysis_results" "$TEST_REPO/scripts"
  printf '.dwp/\n' > "$TEST_REPO/.gitignore"
  git -C "$TEST_REPO" init -q
  printf '# Goal\n\nBind every gate run to its declared check.\n' \
    > "$PLAN/README.md"
  printf 'The developer reviewed and approved this plan.\n' \
    > "$PLAN/analysis_results/HUMAN_NOTE.md"
  # the fixture's declared check, made runnable in the scratch repository
  printf 'raise SystemExit(0)\n' > "$TEST_REPO/scripts/check-schema-contract.py"
}

teardown() {
  rm -rf "$TEST_REPO"
  if find "$SK" -name '__pycache__' -o -name '*.pyc' | grep -q .; then
    echo "PACK PURITY VIOLATION: bytecode left inside the shipped pack"
    find "$SK" -name '__pycache__' -o -name '*.pyc'
    return 1
  fi
}

# Materialize the v6 fixture unchanged except for its plan name (and, with
# `signoff`, an asserted-only AC-human-review); start the task whose
# declared check is $CHECK.
_started() {
  python3 - "$FIXTURE" "$PLAN/draft.json" "${1:-}" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = 'PLAN_gate_binding'
doc['invariants'] = []  # invariant enforcement is covered by tests/v7-amend.bats
if sys.argv[3] == 'signoff':
    # an owned, asserted-only criterion that closes through a sign-off
    doc['acceptance']['criteria'].append({
        'id': 'AC-human-review', 'statement': 'A human reviewed the diff.',
        'observable_check': 'review sign-off recorded',
        'accepted_evidence': ['asserted']})
    for t in doc['tasks']:
        if t['id'] == 'T-publish-schemas':
            t['gate_intent'].append({'criterion': 'AC-human-review',
                                     'check': 'review sign-off recorded'})
json.dump(doc, open(sys.argv[2], 'w'), indent=2, sort_keys=True)
PY
  (
    cd "$TEST_REPO" || exit 1
    python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" \
      --authority bats --mechanism plan_authorship >/dev/null &&
    python3 "$LEDGER" --plan "$PLAN" start --task "$TASK" >/dev/null
  )
}

_gate() { # _gate <json command>
  (cd "$TEST_REPO" && python3 "$LEDGER" --plan "$PLAN" gate --task "$TASK" \
    --criterion "$AC" --json "$1")
}

_gate_runs() { grep -c '"type":"gate_run"' "$PLAN/journal.ndjson" || true; }

@test "the declared check runs and records observed evidence" {
  _started || return 1
  run _gate "\"$CHECK\""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == "RAN: exit 0"* ]] || return 1
  python3 - "$PLAN/journal.ndjson" "$CHECK" <<'PY'
import json, sys
runs = [json.loads(l) for l in open(sys.argv[1])
        if json.loads(l)['type'] == 'gate_run']
assert len(runs) == 1, runs
run = runs[0]
assert run['command'] == sys.argv[2], run
assert run['trust'] == 'observed' and run['exit_code'] == 0, run
assert run['actor']['kind'] == 'helper', run
PY
  (cd "$TEST_REPO" && python3 "$LEDGER" --plan "$PLAN" complete --task "$TASK")
}

@test "an allowed-class command that is not the declared check is refused and records nothing" {
  _started || return 1
  before="$(cat "$PLAN/journal.ndjson")"
  # python3 is in scope.allowed_command_classes; the command is not the check
  run _gate '"python3 -c pass"'
  [ "$status" -ne 0 ]
  [[ "$output" == *"'python3 -c pass' is not the check task $TASK declares for $AC"* ]] || return 1
  [[ "$output" == *"($CHECK)"* ]] || return 1
  # the argv form of an undeclared command is refused the same way
  run _gate '["python3", "-c", "pass"]'
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not the check task"* ]] || return 1
  # no gate_run was appended: the journal is byte-identical
  [ "$(_gate_runs)" -eq 0 ]
  [ "$before" = "$(cat "$PLAN/journal.ndjson")" ]
  [ ! -d "$PLAN/gates" ] || [ -z "$(ls -A "$PLAN/gates")" ]
  # and nothing closes the criterion: completion still has zero evidence
  run bash -c "cd '$TEST_REPO' && python3 '$LEDGER' --plan '$PLAN' complete --task '$TASK'"
  [ "$status" -eq 4 ]
}

@test "whitespace-only differences from the declared check are the same check" {
  _started || return 1
  run _gate '"  python3\tscripts/check-schema-contract.py   "'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == "RAN: exit 0"* ]] || return 1
  # the argv form with exactly the check's words is the same check
  run _gate '["python3", "scripts/check-schema-contract.py"]'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(_gate_runs)" -ge 1 ]
  (cd "$TEST_REPO" && python3 "$LEDGER" --plan "$PLAN" complete --task "$TASK")
  # a different argument is not a whitespace difference
  run _gate '"python3 scripts/check-schema-contract.py --skip"'
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not the check task"* ]] || return 1
  # words are compared, not collapsed text: one argv word holding a space
  # is not the check's two words
  run _gate '["python3 scripts/check-schema-contract.py"]'
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not the check task"* ]] || return 1
}

@test "a human sign-off is not an undeclared gate run: conformance stays clean" {
  _started signoff || return 1
  printf 'Reviewed by a human.\n' > "$PLAN/analysis_results/REVIEW_NOTE.md"
  run _gate "\"$CHECK\""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run bash -c "cd '$TEST_REPO' && python3 '$LEDGER' --plan '$PLAN' signoff --task '$TASK' --criterion AC-human-review --evidence-path analysis_results/REVIEW_NOTE.md --authority 'Ada Reviewer'"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q '"trust":"asserted"' "$PLAN/journal.ndjson" || return 1
  run bash "$CONF" --plan "$PLAN" "$TEST_REPO"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"not the check the task declares"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"every gate_run ran the check its task declares"* ]] || { echo "$output"; return 1; }
  run python3 "$AUDIT" "$PLAN" --json
  [ "$status" -eq 0 ]
  python3 -c '
import json, sys
plan = json.loads(sys.stdin.read())["plans"][0]
assert plan["gate_runs_not_declared_check"] == [], plan
' <<<"$output"
}

@test "a recorded gate_run for an undeclared command fails conformance by seq and is audited" {
  _started || return 1
  run _gate "\"$CHECK\""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # control: the honest journal is conformant and audits clean
  run bash "$CONF" --plan "$PLAN" "$TEST_REPO"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"every gate_run ran the check its task declares"* ]] || return 1
  run python3 "$AUDIT" "$PLAN" --json
  [ "$status" -eq 0 ]
  python3 -c '
import json, sys
doc = json.loads(sys.stdin.read())
plan = doc["plans"][0]
assert plan["gate_runs_not_declared_check"] == [], plan
' <<<"$output"
  # a hand-written run of an allowed-class, undeclared command, appended
  # as the next seq (valid JSON, helper actor, seq order kept)
  FORGED_SEQ="$(python3 - "$PLAN/journal.ndjson" <<'PY'
import json, sys
path = sys.argv[1]
events = [json.loads(l) for l in open(path)]
forged = dict([e for e in events if e['type'] == 'gate_run'][-1])
forged['seq'] = events[-1]['seq'] + 1
forged['command'] = 'python3 -c pass'
with open(path, 'a') as fh:
    fh.write(json.dumps(forged, sort_keys=True, separators=(',', ':')) + '\n')
print(forged['seq'])
PY
)"
  [ -n "$FORGED_SEQ" ]
  run bash "$CONF" --plan "$PLAN" "$TEST_REPO"
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate_run seq $FORGED_SEQ ($TASK/$AC) ran 'python3 -c pass', not the check the task declares"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"NOT CONFORMANT"* ]] || return 1
  run python3 "$AUDIT" "$PLAN" --json
  [ "$status" -eq 0 ]
  FORGED_SEQ="$FORGED_SEQ" TASK="$TASK" AC="$AC" python3 -c '
import json, os, sys
doc = json.loads(sys.stdin.read())
plan = doc["plans"][0]
listed = plan["gate_runs_not_declared_check"]
assert listed == [{"seq": int(os.environ["FORGED_SEQ"]),
                   "task": os.environ["TASK"],
                   "criterion": os.environ["AC"]}], listed
' <<<"$output"
}
