#!/usr/bin/env bats
# The handoff-write step (guide/swarm.md section 17.5): one named step any
# asker cites ("the plan tool's handoff-write step"), judged done by a
# watcher from plan status alone - pending_handoff, handoff.from_pane and
# handoff.written_at - never by reading the packet.
# Every `[[ ]]` ends in `|| false` (bash 3.2 does not errexit on it).
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
SWARM="$SK/shared/swarm.py"
STATUS="$SK/shared/plan_status.py"
FIX="$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json"
export PYTHONDONTWRITEBYTECODE=1

flat() { tr '\n' ' ' < "$1" | tr -s ' '; }

setup() {
    WORK="$(cd "$(mktemp -d)" && pwd -P)"
    REPO="$WORK/repo"
    DWP="$REPO/.dwp"
    PLAN="$DWP/plans/PLAN_001_step"
    mkdir -p "$REPO/src" "$PLAN/analysis_results"
    printf 'x = 1\n' > "$REPO/src/product.py"
    printf '.dwp/\n' > "$REPO/.gitignore"
    git -C "$REPO" init -q -b main
    git -C "$REPO" add -A
    git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
    printf '# Goal\n\nstep.\n' > "$PLAN/README.md"
    python3 - "$FIX" "$PLAN/draft.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = 'PLAN_001_step'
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
json.dump(doc, open(sys.argv[2], 'w'))
PY
    # the verbatim request a v8 materialize requires (create/v6.md)
    mkdir -p "$PLAN/analysis_results" && printf 'bats fixture request\n' > "$PLAN/analysis_results/HUMAN_NOTE.md"
    python3 "$LEDGER" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship >/dev/null
    rm -f "$PLAN/draft.json"
    T1="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["tasks"][0]["id"])' "$PLAN/contract.json")"
    cd "$REPO"
}

teardown() { rm -rf "$WORK"; }

@test "the guide names the handoff-write step and how a watcher judges it done" {
    flat "$SK/guide/swarm.md" | grep -qF -- '**The handoff-write step.** This is the step a request for "the plan tool'"'"'s handoff-write step" names, whoever asks'
    flat "$SK/guide/swarm.md" | grep -qF -- 'run `swarm.py handoff write` **once** with your own pane in `from.pane`'
    flat "$SK/guide/swarm.md" | grep -qF -- 'reads `pending_handoff` for the plan, with `handoff.from_pane` equal to your pane and `handoff.written_at` after the ask; a watcher judges it from those three fields and never reads the packet'
    flat "$SK/execute/v6.md" | grep -qF -- 'run the **handoff-write step** once, notify the lead, stop'
    flat "$SK/execute/v6.md" | grep -qF -- 'asking for "the plan tool'"'"'s handoff-write step" means the same'
}

@test "after the step, plan status alone shows it done: state, author pane, time after the ask" {
    python3 "$LEDGER" --plan "$PLAN" start --task "$T1" >/dev/null
    asked="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    sleep 1
    printf '{"step":"s","done":[],"verified":[],"not_verified":[],"next":["continue %s"],"open_asks":[],"decisions":[],"lead":null,"epoch":1,"from":{"agent":"claude","vendor":"anthropic","profile":"@w","pane":"w1:p1","capacity":"unknown"}}' "$T1" \
      | python3 "$SWARM" handoff write --plan "$PLAN" --task "$T1" --reason usage_limit --json - >/dev/null
    python3 "$STATUS" --dwp "$DWP" --json | python3 -c '
import json, sys
p = json.load(sys.stdin)["plans"][0]
assert p["state"] == "pending_handoff", p["state"]
assert p["handoff"]["from_pane"] == "w1:p1", p["handoff"]
assert p["handoff"]["reason"] == "usage_limit", p["handoff"]
assert p["handoff"]["written_at"] > sys.argv[1], (p["handoff"]["written_at"], sys.argv[1])
' "$asked"
}
