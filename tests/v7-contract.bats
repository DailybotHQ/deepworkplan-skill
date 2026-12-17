#!/usr/bin/env bash
# Contract generation v7 (spec/V7_CONTRACT.md): v7 = v6 + the parallel_safe
# task marker + the delegation journal event, detected by schema URL, never
# mixed, driven end to end through the SHIPPED helpers: materialize routing
# (v7 and v6), the record-layer delegation gate and its recorded refusals,
# launch -> collect/cancel transitions, a delegation never closing a
# criterion, the v6 loop helpers (scheduler, views, receipt, export,
# benchmark) on a v7 plan, and the ledger fingerprint covering directory
# entries of a touched surface.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
SHARED="$SK/shared"
LEDGER="$SHARED/ledger.py"
CV6="$SHARED/contract_v6.py"
CFG="$SHARED/config.py"
FIX="$REPO_ROOT/tests/fixtures/v7"
export PYTHONDONTWRITEBYTECODE=1

setup() {
  WORK="$(cd "$(mktemp -d)" && pwd -P)"
  export HOME="$WORK/home"
  mkdir -p "$HOME" "$WORK/bin"
  REPO="$WORK/repo"
  PLAN="$REPO/.dwp/plans/PLAN_v7_fixture_minimal"
  mkdir -p "$PLAN/analysis_results" "$REPO/src"
  printf '# Goal\n\nv7 records.\n' > "$PLAN/README.md"
  printf 'x = 1\n' > "$REPO/src/product.py"
  # a git work tree: read-only delegates are verified against it
  git -C "$REPO" init -q
  printf '.dwp/\n' > "$REPO/.gitignore"
  git -C "$REPO" add -A && git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
  printf '#!/bin/sh\necho "{\\"interface\\": 1}"\n' > "$WORK/bin/ak"
  chmod +x "$WORK/bin/ak"
  DIGEST="sha256:$(printf 'prompt' | shasum -a 256 | cut -c1-64)"
}

teardown() { rm -rf "$WORK"; }

# _draft [generation] [jq-like python mutation]
_draft() {
  python3 - "$FIX/contract-minimal-v7.json" "$PLAN/draft.json" "${1:-v7}" "${2:-}" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['invariants'] = []  # invariant enforcement is covered by tests/v7-amend.bats
if sys.argv[3] == 'v6':
    doc['schema'] = 'https://deepworkplan.com/schema/plan-contract/v6.json'
    for t in doc['tasks']:
        t.pop('parallel_safe', None)
doc['scope']['allowed_command_classes'] = ['python3']
doc['scope']['allowed_paths'] = ['src/']
for t in doc['tasks']:
    t['touched_surface'] = ['src/product.py']
    # the gate runner records evidence only for the declared check: every
    # gate this suite runs is the check it declares
    for g in t['gate_intent']:
        g['check'] = 'python3 --version'
if sys.argv[4]:
    exec(sys.argv[4])
json.dump(doc, open(sys.argv[2], 'w'), indent=2)
PY
}
_materialize() { python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship; }
_launch() { # _launch <task> [extra-json-fields]
  PATH="$WORK/bin:$PATH" python3 "$LEDGER" --plan "$PLAN" delegate launch --task "$1" \
    --json "{\"transport\": \"headless\", \"via\": \"agentkit\", \"prompt_digest\": \"$DIGEST\"${2:+, $2}}"
}
_types() { python3 -c 'import json,sys; print(" ".join(json.loads(l)["type"] for l in open(sys.argv[1])))' "$PLAN/journal.ndjson"; }

@test "fixtures: the ledger-generated v7 contract and journal validate at runtime" {
  run python3 "$CV6" validate-contract "$FIX/contract-minimal-v7.json"
  [ "$status" -eq 0 ]
  run python3 "$CV6" validate-journal "$FIX/journal-delegation-v7.ndjson" --contract "$FIX/contract-minimal-v7.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"delegation x2"* ]] || return 1
}

@test "materialize routes by contract URL: v7 manifest and v7 events" {
  _draft v7; run _materialize
  [ "$status" -eq 0 ]
  grep -qF '"schema": "https://deepworkplan.com/schema/plan-manifest/v7.json"' "$PLAN/manifest.json"
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  python3 - "$PLAN/journal.ndjson" <<'PY'
import json, sys
urls = {json.loads(l)['schema'] for l in open(sys.argv[1])}
assert urls == {'https://deepworkplan.com/schema/journal-event/v7.json'}, urls
PY
}

@test "an explicit v6 contract still materializes v6, and a v6 contract cannot carry parallel_safe" {
  _draft v6; run _materialize
  [ "$status" -eq 0 ]
  grep -qF 'plan-manifest/v6.json' "$PLAN/manifest.json"
  grep -qF 'journal-event/v6.json' "$PLAN/journal.ndjson"
  rm -rf "$PLAN"/{manifest.json,contract.json,journal.ndjson}
  _draft v6 "doc['tasks'][0]['parallel_safe'] = True"
  run _materialize
  [ "$status" -ne 0 ]
  [[ "$output" == *"parallel_safe"* ]] || return 1
}

@test "a v6 plan never records delegation: refused and the refusal recorded" {
  _draft v6; _materialize >/dev/null
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  run _launch T-publish-schemas
  [ "$status" -eq 5 ]
  [[ "$output" == *"only v7 and later plans record delegation"* ]] || return 1
  [ "$(_types)" = "approval task_start refusal" ]
}

@test "gate: no agent_delegation grant refuses" {
  _draft v7 "doc['permissions']['granted'].remove('agent_delegation'); doc['permissions']['not_granted'].append('agent_delegation')"
  _materialize >/dev/null
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  run _launch T-publish-schemas
  [ "$status" -eq 5 ]
  [[ "$output" == *"does not grant agent_delegation"* ]] || return 1
}

@test "gate: an unstarted task, an unmarked task, an unenabled or mismatched addon refuse" {
  _draft v7 "doc['tasks'][1]['prerequisites'] = []"  # ordering is covered by the X-3 tests below
  _materialize >/dev/null
  run _launch T-publish-schemas
  [ "$status" -eq 5 ]; [[ "$output" == *"has not started"* ]] || return 1
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  # registry does not enable agentkit yet
  run _launch T-publish-schemas
  [ "$status" -eq 5 ]; [[ "$output" == *"is not enabled and detected"* ]] || return 1
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  # transport mismatch: agentkit is headless
  run env PATH="$WORK/bin:$PATH" python3 "$LEDGER" --plan "$PLAN" delegate launch --task T-publish-schemas \
      --json "{\"transport\": \"interactive\", \"via\": \"agentkit\", \"prompt_digest\": \"$DIGEST\"}"
  [ "$status" -eq 5 ]; [[ "$output" == *"carries transport 'headless'"* ]] || return 1
  # unmarked task (T-ship-validator is not parallel_safe), writing delegate
  python3 "$LEDGER" --plan "$PLAN" start --task T-ship-validator >/dev/null
  run _launch T-ship-validator '"worktree": "../wt"'
  [ "$status" -eq 5 ]; [[ "$output" == *"not marked parallel_safe"* ]] || return 1
  # every refusal is a recorded event
  [ "$(_types | tr ' ' '\n' | grep -c refusal)" -eq 4 ]
}

@test "a read-only delegate (worktree null) may run on an unmarked task" {
  _draft v7 "doc['tasks'][1]['prerequisites'] = []"  # ordering is covered by the X-3 tests below
  _materialize >/dev/null
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-ship-validator >/dev/null
  run _launch T-ship-validator '"worktree": null'
  [ "$status" -eq 0 ]
  [[ "$output" == *"launched"* ]] || return 1
}

@test "transitions: launch -> collect once; terminal states refuse; observe is read-only" {
  _draft v7; _materialize >/dev/null
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  run _launch T-publish-schemas '"delegation_id": "d1", "kind": "claude", "worktree": "../wt-d1"'
  [ "$status" -eq 0 ]
  run _launch T-publish-schemas '"delegation_id": "d1"'
  [ "$status" -eq 5 ]; [[ "$output" == *"already recorded"* ]] || return 1
  echo done > "$PLAN/analysis_results/d1.txt"
  run python3 "$LEDGER" --plan "$PLAN" delegate collect --task T-publish-schemas \
      --json '{"delegation_id": "d1", "state": "completed", "result_path": "analysis_results/d1.txt"}'
  [ "$status" -eq 0 ]
  grep -qF '"result_digest":"sha256:' "$PLAN/journal.ndjson"
  run python3 "$LEDGER" --plan "$PLAN" delegate cancel --task T-publish-schemas --json '{"delegation_id": "d1"}'
  [ "$status" -eq 5 ]; [[ "$output" == *"already completed"* ]] || return 1
  before="$(shasum -a 256 "$PLAN/journal.ndjson")"
  run python3 "$LEDGER" --plan "$PLAN" delegate observe
  [ "$status" -eq 0 ]
  [[ "$output" == *'"state": "completed"'* ]] || return 1
  [ "$before" = "$(shasum -a 256 "$PLAN/journal.ndjson")" ]
}

@test "a raw append cannot write a delegation event" {
  _draft v7; _materialize >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" append --type delegation \
      --json '{"task": "T-publish-schemas", "delegation_id": "x", "transport": "headless", "via": "agentkit", "state": "completed"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"produced only by"* ]] || return 1
}

@test "a completed delegation never closes a criterion: the parent's runner does" {
  _draft v7; _materialize >/dev/null
  python3 "$CFG" enable agentkit --repo "$REPO" >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  _launch T-publish-schemas '"delegation_id": "d2"' >/dev/null
  python3 "$LEDGER" --plan "$PLAN" delegate collect --task T-publish-schemas \
      --json '{"delegation_id": "d2", "state": "completed"}' >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" complete --task T-publish-schemas
  [ "$status" -eq 4 ]
  run python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas \
      --criterion AC-valid-contract-shape --json '"python3 --version"'
  [ "$status" -eq 0 ]
  run python3 "$LEDGER" --plan "$PLAN" complete --task T-publish-schemas
  [ "$status" -eq 0 ]
}

@test "the v6 loop helpers serve a v7 plan: scheduler, views, receipt, export, verify" {
  _draft v7; _materialize >/dev/null
  run python3 "$SHARED/scheduler.py" ready "$PLAN"
  [ "$status" -eq 0 ]; [[ "$output" == *'"task": "T-publish-schemas"'* ]] || return 1
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"' >/dev/null
  python3 "$LEDGER" --plan "$PLAN" complete --task T-publish-schemas >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" project;               [ "$status" -eq 0 ]
  grep -qF 'plan-snapshot/v6.json' "$PLAN/state.json"
  run python3 "$SHARED/views.py" --plan "$PLAN" render --all;  [ "$status" -eq 0 ]
  run python3 "$SHARED/outcomes.py" --plan "$PLAN" receipt;    [ "$status" -eq 0 ]
  run python3 "$LEDGER" --plan "$PLAN" export --dest "$WORK/export"; [ "$status" -eq 0 ]
  run python3 "$CV6" validate-journal "$PLAN/journal.ndjson" --contract "$PLAN/contract.json"
  [ "$status" -eq 0 ]
  run python3 "$SHARED/context_manifest.py" --plan "$PLAN" manifest --task T-ship-validator --md
  [ "$status" -eq 0 ]
}

@test "benchmark measures a v7 plan as generation v7, with learnings derived from its journal (X-1)" {
  _draft v7; _materialize >/dev/null
  mkdir -p "$REPO/.dwp"
  printf '%s\n' '{"benchmark": {"enabled": true, "learnings": true}}' > "$REPO/.dwp/config.json"
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  # a refused completion is a recorded refusal: the derived learnings half copies its reason
  run python3 "$LEDGER" --plan "$PLAN" complete --task T-publish-schemas
  [ "$status" -ne 0 ]
  # benchmark-record v1 carries release versions only: under a pre-release-
  # stamped pack, run the benchmark from a copy stamped with its release base.
  # tests/v6-benchmark.bats applies the same version rule file-wide in
  # setup_file; here the copy is local to this one case, and both report
  # runs below use it.
  local bench="$SHARED/benchmark.py"
  if grep -qE '^version: "[0-9]+\.[0-9]+\.[0-9]+-' "$SK/SKILL.md"; then
    cp -R "$SK" "$WORK/pack-release"
    sed -i.bak -E 's/^version: "([0-9]+\.[0-9]+\.[0-9]+)-[^"]*"/version: "\1"/' "$WORK/pack-release/SKILL.md"
    rm -f "$WORK/pack-release/SKILL.md.bak"
    bench="$WORK/pack-release/shared/benchmark.py"
  fi
  run python3 "$bench" report --plan "$PLAN"
  [ "$status" -eq 0 ]
  [[ "$output" != *"not measured"* ]] || return 1
  python3 - "$PLAN" <<'PY'
import json, sys
plan = sys.argv[1]
rec = json.load(open(plan + '/analysis_results/benchmark.json'))
lrn = json.load(open(plan + '/analysis_results/learnings.json'))
assert rec['generation'] == 'v7', rec['generation']
assert lrn['generation'] == 'v7', lrn['generation']
assert any(d['event_type'] == 'refusal' for d in lrn['derived']), lrn['derived']
assert lrn['curated'] == []
PY
  [ -s "$PLAN/analysis_results/DWP_REPORT.md" ]
  # rerun is byte-identical (determinism contract)
  cp "$PLAN/analysis_results/benchmark.json" "$BATS_TEST_TMPDIR/b1.json"
  rm -f "$PLAN/analysis_results/benchmark.json"
  run python3 "$bench" report --plan "$PLAN"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/b1.json" "$PLAN/analysis_results/benchmark.json"
}

@test "benchmark still refuses a plan that is neither v6 nor v7 (v5 line frozen)" {
  _draft v7; _materialize >/dev/null
  mkdir -p "$REPO/.dwp"
  printf '%s\n' '{"benchmark": {"enabled": true}}' > "$REPO/.dwp/config.json"
  python3 - "$PLAN/manifest.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1])); m['schema'] = 'https://deepworkplan.com/schema/plan-manifest/v5.json'
json.dump(m, open(sys.argv[1], 'w'))
PY
  run python3 "$SHARED/benchmark.py" report --plan "$PLAN"
  [ "$status" -eq 0 ]
  [[ "$output" == *"not measured"* ]] || return 1
  [ ! -f "$PLAN/analysis_results/benchmark.json" ]
}

@test "the gate fingerprint covers files inside a directory touched surface" {
  _draft v7 "doc['tasks'][0]['touched_surface'] = ['src/']"
  _materialize >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"'
  [[ "$output" == RAN:* ]] || return 1
  first="$(printf '%s' "$output" | sed -E 's/.*fingerprint ([0-9a-f]+).*/\1/')"
  run python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"'
  [[ "$output" == REUSED:* ]] || return 1
  printf 'x = 2\n' > "$REPO/src/product.py"
  run python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"'
  [[ "$output" == RAN:* ]] || return 1
  second="$(printf '%s' "$output" | sed -E 's/.*fingerprint ([0-9a-f]+).*/\1/')"
  [ "$first" != "$second" ]
}

@test "docs: V7_CONTRACT.md is normative and indexed; create and the router route v7" {
  c() { tr '\n' ' ' < "$1" | tr -s ' ' | grep -qF -- "$2"; }
  c "$SK/spec/V7_CONTRACT.md" 'A delegation is **not evidence**.'
  c "$SK/spec/V7_CONTRACT.md" 'A raw `append --type delegation` MUST be refused'
  grep -qF '[`V7_CONTRACT.md`](V7_CONTRACT.md)' "$SK/spec/README.md"
  c "$SK/create/v6.md" '**v8 is the default for new plans on the 8.x pack**'
  c "$SK/SKILL.md" '(contract generation v6–v8, `spec/V6_LIFECYCLE.md`)'
  c "$SK/spec/V6_LIFECYCLE.md" 'A plan never changes generation'
}

@test "benchmark never labels a pre-release pack as a release: not measured, one line" {
  PACK="$WORK/pack"
  cp -R "$SK" "$PACK"
  sed -i.bak 's/^version: ".*"/version: "7.0.0-beta.1"/' "$PACK/SKILL.md" && rm -f "$PACK/SKILL.md.bak"
  run python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import benchmark; print(benchmark.pack_version())' "$PACK/shared"
  [ "$output" = "7.0.0-beta.1" ]
  _draft v6; _materialize >/dev/null
  mkdir -p "$REPO/.dwp"
  printf '%s\n' '{"benchmark": {"enabled": true}}' > "$REPO/.dwp/config.json"
  run python3 "$PACK/shared/benchmark.py" report --plan "$PLAN"
  [ "$status" -eq 0 ]
  [[ "$output" == *"this pack is a pre-release (7.0.0-beta.1)"*"not measured"* ]] || return 1
  [ ! -f "$PLAN/analysis_results/benchmark.json" ]
  find "$PACK" -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null || true
}

# ---------------------------------------- draft checks + CLI (F-02/F-08/F-14/F-24)

@test "validate-contract and materialize refuse gate checks the runner would refuse (F-02)" {
  _draft v7 "doc['tasks'][0]['gate_intent'][0]['check'] = 'cd src && python3 -V'" || return 1
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"check 'cd src && python3 -V' starts with 'cd', outside scope.allowed_command_classes ['python3']"* ]] || return 1
  [[ "$output" == *"bash -c '...' with bash declared"* ]] || return 1
  run _materialize
  [ "$status" -ne 0 ] && [[ "$output" == *"the gate runner would refuse it"* ]] || { echo "$output"; return 1; }
  [ ! -e "$PLAN/contract.json" ] || return 1
  # the documented wrapper passes; an absolute path is judged by its basename
  _draft v7 "doc['scope']['allowed_command_classes'] = ['python3', 'bash']; doc['tasks'][0]['gate_intent'][0]['check'] = \"bash -c 'cd src && python3 -V'\"; doc['tasks'][1]['gate_intent'][0]['check'] = '/usr/bin/python3 -V'"
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # a recorded contract keeps loading: --recorded reports draft checks as WARN
  _draft v7 "doc['tasks'][0]['gate_intent'][0]['check'] = 'pytest -q'"
  run python3 "$CV6" validate-contract "$PLAN/draft.json" --recorded
  [ "$status" -eq 0 ] && [[ "$output" == *"WARN contract.tasks: T-publish-schemas"* ]] || { echo "$output"; return 1; }
}

@test "--help works in any position and --parent is named for revisions (F-14)" {
  run python3 "$CV6" validate-contract --help
  [ "$status" -eq 0 ] && [[ "$output" == *"--parent FILE"*"--recorded"* ]] || { echo "$output"; return 1; }
  run python3 "$LEDGER" --plan "$PLAN" gate --help
  [ "$status" -eq 0 ] && [[ "$output" == *"signoff --criterion AC"* ]] || { echo "$output"; return 1; }
  run python3 "$SHARED/outcomes.py" --plan "$PLAN" receipt --help
  [ "$status" -eq 0 ] && [[ "$output" == *"receipt [--evaluator"* ]] || { echo "$output"; return 1; }
  _draft v7 "doc['revision'] = 2; doc['parent_contract_id'] = 'a' * 64"
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 1 ] && [[ "$output" == *"pass the earlier revision as --parent FILE"* ]] || { echo "$output"; return 1; }
}

@test "v7 is labelled v7: validator line, ledger identity and snapshot (F-08, F-24)" {
  _draft v7 && _materialize >/dev/null || return 1
  run python3 "$CV6" validate-contract "$PLAN/contract.json"
  [[ "$output" == *"OK: v7 contract valid"* ]] || { echo "$output"; return 1; }
  cd "$REPO"
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"' >/dev/null
  python3 "$LEDGER" --plan "$PLAN" project >/dev/null
  grep -qF '"identity":"dwp-ledger/7.0"' "$PLAN/journal.ndjson" || return 1
  ! grep -qF 'dwp-ledger/6.0' "$PLAN/journal.ndjson" || return 1
  grep -qF '"generated_by": "dwp-ledger/7.0"' "$PLAN/state.json" || return 1
  # a v6 plan keeps its v6 labels
  rm -rf "$PLAN/journal.ndjson" "$PLAN/contract.json" "$PLAN/manifest.json" "$PLAN/state.json" "$PLAN/evidence.jsonl" "$PLAN/gates"
  _draft v6 && _materialize >/dev/null || return 1
  run python3 "$CV6" validate-contract "$PLAN/contract.json"
  [[ "$output" == *"OK: v6 contract valid"* ]] || return 1
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"' >/dev/null
  grep -qF '"identity":"dwp-ledger/6.0"' "$PLAN/journal.ndjson"
}

@test "receipt without --out prints the body on stdout and the summary on stderr (F-08)" {
  _draft v7 && _materialize >/dev/null || return 1
  python3 "$SHARED/outcomes.py" --plan "$PLAN" receipt > "$WORK/body.json" 2> "$WORK/summary.txt" || return 1
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["totals"]["criteria"] == 3' "$WORK/body.json" || return 1
  grep -qF 'OK: receipt stdout' "$WORK/summary.txt"
}

@test "ledger start refuses a task whose prerequisites are not complete: exit 3, recorded (X-3)" {
  _draft v7; _materialize >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" start --task T-ship-validator
  [ "$status" -eq 3 ]
  [[ "$output" == *"prerequisite"*"T-publish-schemas"* ]] || return 1
  grep -q '"type": *"refusal"' "$PLAN/journal.ndjson"
  grep -q 'prerequisite(s) not complete: T-publish-schemas' "$PLAN/journal.ndjson"
  # no task_start was recorded for the refused task
  ! grep -q '"type": *"task_start"' "$PLAN/journal.ndjson"
  # the task without prerequisites still starts
  run python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas
  [ "$status" -eq 0 ]
}

@test "ledger start accepts a task once its prerequisite is complete (X-3)" {
  _draft v7; _materialize >/dev/null
  python3 "$LEDGER" --plan "$PLAN" start --task T-publish-schemas >/dev/null
  run python3 "$LEDGER" --plan "$PLAN" gate --task T-publish-schemas --criterion AC-valid-contract-shape --json '"python3 --version"'
  [ "$status" -eq 0 ]
  run python3 "$LEDGER" --plan "$PLAN" complete --task T-publish-schemas
  [ "$status" -eq 0 ]
  run python3 "$LEDGER" --plan "$PLAN" start --task T-ship-validator
  [ "$status" -eq 0 ]
}

# parallel_safe semantic-overlap warning (R8, ADR 0006): warn, never refuse.
_two_parallel() { # _two_parallel SURFACE_A SURFACE_B [chained]
  _draft v7 "
first, second = doc['tasks'][0], doc['tasks'][1]
for t in (first, second):
    t['parallel_safe'] = True
first['touched_surface'] = ['$1']
second['touched_surface'] = ['$2']
second['prerequisites'] = [first['id']] if '${3:-}' == 'chained' else []
first['prerequisites'] = []
doc['scope']['allowed_paths'] = ['src/', 'db/']
"
}

@test "parallel_safe siblings sharing a surface draw a warning, and validation still passes" {
  _two_parallel src/product.py src/product.py
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  grep -q '^WARN parallel_safe tasks .* share touched surface src/product.py' <<<"$output"
}

@test "a directory surface overlapping a file inside it is a shared surface" {
  _two_parallel src/ src/product.py
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  grep -q 'share touched surface' <<<"$output"
}

@test "disjoint parallel_safe surfaces draw no warning" {
  _two_parallel src/a.py src/b.py
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  run grep -q 'parallel_safe tasks' <<<"$output"
  [ "$status" -ne 0 ]
}

@test "two writers of shared interfaces draw a warning even with distinct files" {
  _two_parallel db/migrations/001.sql src/schema.json
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  grep -q 'both touch shared interfaces' <<<"$output"
}

@test "tasks ordered by a prerequisite never run concurrently and draw no warning" {
  _two_parallel src/product.py src/product.py chained
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  run grep -q 'parallel_safe tasks' <<<"$output"
  [ "$status" -ne 0 ]
}

@test "shared-interface markers match whole path tokens, not substrings" {
  _two_parallel src/protocol.py docs/schema-guide.md
  run python3 "$CV6" validate-contract "$PLAN/draft.json"
  [ "$status" -eq 0 ]
  run grep -q 'both touch shared interfaces' <<<"$output"
  [ "$status" -ne 0 ]
}
