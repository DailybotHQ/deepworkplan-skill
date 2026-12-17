#!/usr/bin/env bash
# The plan status read surface (spec/PLAN_STATE.md section 9):
# shared/plan_status.py --json prints dwp-plan-status/v1 for every plan, one
# state each, read-only - the document a daemon reads instead of a plan's
# internal files.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
STATUS="$SK/shared/plan_status.py"
SCHEMA="$SK/spec/schema/dwp-plan-status-v1.schema.json"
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

# _plan NAME [orch] -> materializes a two-task v8 plan; sets PLAN, T1, AC1, T2, AC2.
_plan() {
  PLAN="$DWP/plans/$1"
  mkdir -p "$PLAN/analysis_results"
  printf '# Goal\n\nstatus.\n' > "$PLAN/README.md"
  python3 - "$FIX" "$PLAN/draft.json" "$1" "${2:-}" <<'PY'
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
    t['prerequisites'] = []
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
if sys.argv[4] == 'orch':
    doc['tasks'][0]['routing'] = {'kind_preference': ['codex', 'claude'], 'vendor': 'different'}
    doc['scheduling']['pool'] = ['claude@work', 'codex@default']
    doc['scheduling']['worker_exhaustion'] = 'repick_any'
    doc['autonomy'] = {'appointment': 'allowed', 'successor_kinds': ['claude', 'codex']}
json.dump(doc, open(sys.argv[2], 'w'), indent=2)
PY
  # the verbatim request a v8 materialize requires (create/v6.md)
  mkdir -p "$PLAN/analysis_results" && printf 'bats fixture request\n' > "$PLAN/analysis_results/HUMAN_NOTE.md"
  run python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  rm -f "$PLAN/draft.json"
  _ids="$(python3 -c 'import json,sys; t=json.load(open(sys.argv[1]))["tasks"]; print(t[0]["id"], t[0]["gate_intent"][0]["criterion"], t[1]["id"], t[1]["gate_intent"][0]["criterion"])' "$PLAN/contract.json")"
  read -r T1 AC1 T2 AC2 <<< "$_ids"
}

_ledger() { (cd "$REPO" && python3 "$LEDGER" --plan "$PLAN" "$@"); }

_close() { # _close TASK CRITERION
  _ledger start --task "$1" >/dev/null
  _ledger gate --task "$1" --criterion "$2" --json '"python3 -c pass"' >/dev/null
  _ledger complete --task "$1" >/dev/null
}

# _field NAME EXPR -> evaluates EXPR over `p`, the named plan's entry.
_field() {
  python3 "$STATUS" --dwp "$DWP" --json | python3 -c '
import json, sys
doc = json.load(sys.stdin)
p = next(x for x in doc["plans"] if x["plan"] == sys.argv[1])
print(eval(sys.argv[2]))' "$1" "$2"
}

@test "no plans directory reports an empty list and exits 0" {
  run python3 "$STATUS" --dwp "$DWP" --json
  [ "$status" -eq 0 ]
  [[ "$output" == *'"plans": []'* ]] || return 1
  [[ "$output" == *'dwp-plan-status/v1.json'* ]] || return 1
}

@test "a materialized v8 plan is not_started and approved" {
  _plan PLAN_001_fresh
  [ "$(_field PLAN_001_fresh 'p["state"]')" = "not_started" ]
  [ "$(_field PLAN_001_fresh 'p["approved"]')" = "True" ]
  [ "$(_field PLAN_001_fresh 'p["generation"]')" = "v8" ]
  [ "$(_field PLAN_001_fresh 'p["current_task"]')" = "$T1" ]
  [ "$(_field PLAN_001_fresh 'p["path"]')" = "plans/PLAN_001_fresh" ]
}

@test "a started task makes the plan in_progress" {
  _plan PLAN_002_started
  _ledger start --task "$T1" >/dev/null
  [ "$(_field PLAN_002_started 'p["state"]')" = "in_progress" ]
  [ "$(_field PLAN_002_started '(p["tasks"]["total"], p["tasks"]["completed"])')" = "(2, 0)" ]
}

@test "a human-resolved blocker is blocked_human, a lead-resolved one blocked_lead" {
  _plan PLAN_003_blocked
  _ledger start --task "$T1" >/dev/null
  _ledger block --task "$T1" --json '{"reason":"needs a login","needs":"the developer signs in","class":"C2"}' >/dev/null
  [ "$(_field PLAN_003_blocked 'p["state"]')" = "blocked_human" ]
  [ "$(_field PLAN_003_blocked 'p["blocker"]["needs"]')" = "the developer signs in" ]
  [ "$(_field PLAN_003_blocked 'p["blocker"]["class"]')" = "C2" ]
  _ledger unblock --task "$T1" --note resolved >/dev/null
  _ledger block --task "$T1" --json '{"reason":"pool spent","needs":"an account with room","class":"C7","resolver":"lead"}' >/dev/null
  [ "$(_field PLAN_003_blocked 'p["state"]')" = "blocked_lead" ]
  [ "$(_field PLAN_003_blocked 'p["blocker"]["resolver"]')" = "lead" ]
}

@test "a pending handoff packet is pending_handoff until it is accepted" {
  _plan PLAN_004_handoff
  _ledger start --task "$T1" >/dev/null
  mkdir -p "$PLAN/analysis_results/handoff"
  printf '{"task":"%s","reason":"capacity_critical","from":{"pane":"w1:p2"}}' "$T1" \
    > "$PLAN/analysis_results/handoff/20261128T000000000000Z-$T1.json"
  [ "$(_field PLAN_004_handoff 'p["state"]')" = "pending_handoff" ]
  [ "$(_field PLAN_004_handoff 'p["handoff"]["from_pane"]')" = "w1:p2" ]
  [ "$(_field PLAN_004_handoff 'p["handoff"]["reason"]')" = "capacity_critical" ]
  [ "$(_field PLAN_004_handoff 'p["handoff"]["written_at"]')" = "None" ]
  printf '{"task":"%s","reason":"capacity_critical","from":{"pane":"w1:p2"},"written_at":"2026-11-28T00:00:01Z"}' "$T1" \
    > "$PLAN/analysis_results/handoff/20261128T000001000000Z-$T1.json"
  [ "$(_field PLAN_004_handoff 'p["handoff"]["written_at"]')" = "2026-11-28T00:00:01Z" ]
  [ "$(_field PLAN_004_handoff 'p["handoff"]["packet"]')" = "analysis_results/handoff/20261128T000001000000Z-$T1.json" ]
  printf '{}' > "$PLAN/analysis_results/handoff/20261128T000001000000Z-$T1.superseded.json"
  printf '{}' > "$PLAN/analysis_results/handoff/20261128T000000000000Z-$T1.accepted.json"
  [ "$(_field PLAN_004_handoff 'p["state"]')" = "in_progress" ]
}

@test "every task closed makes the plan completed with no current task" {
  _plan PLAN_005_done
  _close "$T1" "$AC1"
  _close "$T2" "$AC2"
  [ "$(_field PLAN_005_done 'p["state"]')" = "completed" ]
  [ "$(_field PLAN_005_done 'p["current_task"]')" = "None" ]
  [ "$(_field PLAN_005_done 'p["final"]')" = "True" ]
}

@test "a v5 state.json plan and a README-only plan are read without a contract" {
  mkdir -p "$DWP/plans/PLAN_v5_old" "$DWP/plans/PLAN_legacy"
  cat > "$DWP/plans/PLAN_v5_old/state.json" <<'EOF'
{"schema":"https://deepworkplan.com/schema/plan-state/v5.json","status":"in_progress","task_count":3,"completed_count":1,
 "tasks":[{"id":1,"status":"completed"},{"id":2,"status":"blocked"},{"id":3,"status":"pending"}],
 "checkpoint":{"task":2,"step":"x"},"blocked":{"task":2,"reason":"r","since":"s","needs":"approve the release"}}
EOF
  printf '# P\n\n- [x] one\n- [ ] two\n\n```\n- [ ] not a task\n```\n' > "$DWP/plans/PLAN_legacy/README.md"
  [ "$(_field PLAN_v5_old 'p["state"]')" = "blocked_human" ]
  [ "$(_field PLAN_v5_old 'p["generation"]')" = "v5" ]
  [ "$(_field PLAN_v5_old 'p["current_task"]')" = "2" ]
  [ "$(_field PLAN_legacy 'p["state"]')" = "in_progress" ]
  [ "$(_field PLAN_legacy '(p["tasks"]["total"], p["tasks"]["completed"])')" = "(2, 1)" ]
}

@test "unreadable records are unknown with a relative error, never guessed" {
  _plan PLAN_006_broken
  printf '{not json' > "$PLAN/contract.json"
  [ "$(_field PLAN_006_broken 'p["state"]')" = "unknown" ]
  err="$(_field PLAN_006_broken 'p["error"]')"
  [ -n "$err" ]
  [[ "$err" != *"$WORK"* ]] || { echo "absolute path leaked: $err"; return 1; }
}

@test "the report writes nothing" {
  _plan PLAN_007_quiet
  _ledger start --task "$T1" >/dev/null
  before="$(cd "$DWP" && find . -type f -exec shasum {} + | sort; find . | sort)"
  python3 "$STATUS" --dwp "$DWP" --json >/dev/null
  python3 "$STATUS" --dwp "$DWP" >/dev/null
  after="$(cd "$DWP" && find . -type f -exec shasum {} + | sort; find . | sort)"
  [ "$before" = "$after" ]
}

@test "--plan selects one plan; an unknown --plan exits 2" {
  _plan PLAN_008_one
  _plan PLAN_009_two
  run python3 "$STATUS" --dwp "$DWP" --plan PLAN_009_two --json
  [ "$status" -eq 0 ]
  [[ "$output" == *PLAN_009_two* ]] || return 1
  [[ "$output" != *PLAN_008_one* ]] || return 1
  run python3 "$STATUS" --dwp "$DWP" --plan PLAN_nope --json
  [ "$status" -eq 2 ]
}

@test "the output conforms to the shipped dwp-plan-status-v1 schema" {
  _plan PLAN_010_schema
  _ledger start --task "$T1" >/dev/null
  mkdir -p "$DWP/plans/PLAN_legacy"
  printf '# P\n\n- [ ] one\n' > "$DWP/plans/PLAN_legacy/README.md"
  python3 "$STATUS" --dwp "$DWP" --json > "$WORK/out.json"
  # Structural check without third-party modules: every plan carries exactly
  # the schema's required keys plus the optional error, and a known state.
  python3 - "$SCHEMA" "$WORK/out.json" <<'PY'
import json, sys
schema = json.load(open(sys.argv[1]))
doc = json.load(open(sys.argv[2]))
assert doc['schema'] == schema['properties']['schema']['const']
plan = schema['$defs']['plan']
allowed = set(plan['properties'])
states = set(plan['properties']['state']['enum'])
for p in doc['plans']:
    assert set(plan['required']) <= set(p), p
    assert set(p) <= allowed, set(p) - allowed
    assert p['state'] in states, p['state']
try:
    import jsonschema
except ImportError:
    sys.exit(0)
jsonschema.validate(doc, schema)
PY
}

@test "loop fields: began, journal_seq and last_activity follow the journal" {
  _plan PLAN_011_loop
  [ "$(_field PLAN_011_loop 'p["began"]')" = "False" ]
  seq0="$(_field PLAN_011_loop 'p["journal_seq"]')"
  [ "$seq0" -ge 1 ]
  [[ "$(_field PLAN_011_loop 'p["last_activity"]')" == 20??-??-??T??:??:??Z ]] || return 1
  _ledger start --task "$T1" >/dev/null
  [ "$(_field PLAN_011_loop 'p["began"]')" = "True" ]
  [ "$(_field PLAN_011_loop 'p["journal_seq"]')" -gt "$seq0" ]
}

@test "approved is bound to the live contract id, not to any approval" {
  _plan PLAN_012_live
  [ "$(_field PLAN_012_live 'p["approved"]')" = "True" ]
  python3 - "$PLAN/journal.ndjson" <<'EOF'
import json, sys
lines = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
for e in lines:
    if e.get('type') == 'approval':
        e['contract_id'] = '0' * 64
open(sys.argv[1], 'w').write(''.join(json.dumps(e) + '\n' for e in lines))
EOF
  [ "$(_field PLAN_012_live 'p["approved"]')" = "False" ]
}

@test "orchestration reports the current task's routing, the pool and worker exhaustion" {
  _plan PLAN_013_orch orch
  [ "$(_field PLAN_013_orch 'p["orchestration"]["routing"]["kind_preference"]')" = "['codex', 'claude']" ]
  [ "$(_field PLAN_013_orch 'p["orchestration"]["routing"]["vendor"]')" = "different" ]
  [ "$(_field PLAN_013_orch 'p["orchestration"]["pool"]')" = "['claude@work', 'codex@default']" ]
  [ "$(_field PLAN_013_orch 'p["orchestration"]["worker_exhaustion"]')" = "repick_any" ]
  [ "$(_field PLAN_013_orch '(p["orchestration"]["appointment"], p["orchestration"]["successor_kinds"])')" = "('allowed', ['claude', 'codex'])" ]
  _close "$T1" "$AC1"
  [ "$(_field PLAN_013_orch 'p["orchestration"]["routing"]')" = "None" ]
  _plan PLAN_014_plain
  [ "$(_field PLAN_014_plain 'p["orchestration"]')" = "{'appointment': None, 'pool': None, 'routing': None, 'successor_kinds': None, 'worker_exhaustion': None}" ]
  mkdir -p "$DWP/plans/PLAN_legacy"
  printf '# P\n\n- [ ] one\n' > "$DWP/plans/PLAN_legacy/README.md"
  [ "$(_field PLAN_legacy '(p["orchestration"], p["journal_seq"], p["began"])')" = "(None, None, False)" ]
}

@test "delegated lanes: latest record per delegation, open first, pane only when interactive" {
  _plan PLAN_015_lanes
  _ledger start --task "$T1" >/dev/null
  # Delegation records are written by `ledger.py delegate` under a grant;
  # the read surface only folds them, so the fixture appends them as the
  # ledger would have.
  python3 - "$PLAN/journal.ndjson" "$T1" <<'PY'
import json, sys
path, task = sys.argv[1], sys.argv[2]
events = [json.loads(l) for l in open(path) if l.strip()]
seq = max(e['seq'] for e in events)
base = {k: events[-1][k] for k in ('schema', 'plan', 'contract_id')}
def add(**body):
    global seq
    seq += 1
    e = dict(base, type='delegation', seq=seq, ts='2026-12-02T00:00:%02dZ' % seq,
             actor={'kind': 'agent', 'identity': 'lead'}, task=task, **body)
    events.append(e)
add(delegation_id='d1', state='launched', transport='herdr', kind='codex', target='local:w2:p1')
add(delegation_id='d2', state='launched', transport='agentkit', kind='claude', target='/srv/lanes/wt')
add(delegation_id='d1', state='completed', transport='herdr', kind='codex', target='local:w2:p1')
open(path, 'w').write(''.join(json.dumps(e) + '\n' for e in events))
PY
  [ "$(_field PLAN_015_lanes '[(l["id"], l["state"], l["pane"]) for l in p["lanes"]]')" = "[('d2', 'launched', None), ('d1', 'completed', 'local:w2:p1')]" ]
  [ "$(_field PLAN_015_lanes 'p["lanes"][0]["kind"]')" = "claude" ]
  out="$(python3 "$STATUS" --dwp "$DWP" --json)"
  [[ "$out" != *"/srv/lanes"* ]] || { echo "a lane path leaked"; return 1; }
}

@test "the queue is reported with a ready verdict; absent or damaged it is null" {
  _plan PLAN_016_first
  _plan PLAN_017_second
  [ "$(python3 "$STATUS" --dwp "$DWP" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["queue"])')" = "None" ]
  (cd "$REPO" && python3 "$SK/shared/queue.py" --dwp "$DWP" append --plan PLAN_016_first --lead local:w1:p1 >/dev/null)
  (cd "$REPO" && python3 "$SK/shared/queue.py" --dwp "$DWP" append --plan PLAN_017_second --after PLAN_016_first --start launch >/dev/null)
  q() { python3 "$STATUS" --dwp "$DWP" --plan PLAN_017_second --json | python3 -c '
import json, sys
q = json.load(sys.stdin)["queue"]
print([(i["plan"], i["start"], i["approved"], i["ready"]) for i in q["items"]])'; }
  [ "$(q)" = "[('PLAN_016_first', 'prompt-lead', True, True), ('PLAN_017_second', 'launch', True, False)]" ]
  _close "$T1" "$AC1"
  PLAN="$DWP/plans/PLAN_016_first"
  read -r T1 AC1 T2 AC2 <<< "$(python3 -c 'import json,sys; t=json.load(open(sys.argv[1]))["tasks"]; print(t[0]["id"], t[0]["gate_intent"][0]["criterion"], t[1]["id"], t[1]["gate_intent"][0]["criterion"])' "$PLAN/contract.json")"
  _close "$T1" "$AC1"
  _close "$T2" "$AC2"
  [ "$(q)" = "[('PLAN_016_first', 'prompt-lead', True, True), ('PLAN_017_second', 'launch', True, True)]" ]
  printf '{broken' > "$DWP/queue.json"
  [ "$(python3 "$STATUS" --dwp "$DWP" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["queue"])')" = "None" ]
}

@test "a task waiting only on a human sign-off is blocked_human, not in progress or final" {
  _plan PLAN_018_signoff signoff
  [ "$(_field PLAN_018_signoff '(p["state"], p["final"])')" = "('not_started', False)" ]
  _ledger start --task "$T1" >/dev/null
  [ "$(_field PLAN_018_signoff 'p["state"]')" = "blocked_human" ]
  [ "$(_field PLAN_018_signoff '(p["blocker"]["needs"], p["blocker"]["class"], p["blocker"]["resolver"])')" = "('sign-off: $AC1', 'C1', 'human')" ]
  [ "$(_field PLAN_018_signoff 'p["current_task"]')" = "$T1" ]
  run python3 "$SK/shared/next_action.py" --plan "$PLAN" --json
  [[ "$output" == *'"action": "blocked"'* ]] || false
  [[ "$output" == *"sign-off: $AC1"* ]] || false
}

@test "exit codes are stable: 0 reported (unknown included), 2 usage or unknown plan" {
  _plan PLAN_019_exit
  printf '{not json' > "$PLAN/contract.json"
  run python3 "$STATUS" --dwp "$DWP" --json
  [ "$status" -eq 0 ]
  run python3 "$STATUS" --json
  [ "$status" -eq 2 ]
  run python3 "$STATUS" --dwp "$DWP" --no-such-flag
  [ "$status" -eq 2 ]
  run python3 "$STATUS" --dwp "$DWP" --plan PLAN_missing
  [ "$status" -eq 2 ]
  tr '\n' ' ' < "$SK/spec/PLAN_STATE.md" | tr -s ' ' | grep -qF -- 'a consumer pins the pack release tag it was built against'
  [ "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["$id"])' "$SCHEMA")" = "https://deepworkplan.com/schema/dwp-plan-status/v1.json" ]
}
