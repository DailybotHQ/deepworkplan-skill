#!/usr/bin/env bats
# End-to-end handoff drill (guide/swarm.md §17.3-§17.6, resume cold start,
# spec/PLAN_STATE.md §9), all on fakes: a v8 plan is in progress; the
# executing agent's fake `ak` goes critical, so it writes a dwp-handoff-v1
# packet and stops; the daemon's read surface reports pending_handoff with
# the author's pane; the author is refused at accept; a second pane accepts;
# the plan reads in_progress again and the successor continues the task to
# completion. No network, no real account, no addon.
# Every `[[ ]]` ends in `|| false` (bash 3.2 does not errexit on it).
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
LEDGER="$SK/shared/ledger.py"
SWARM="$SK/shared/swarm.py"
STATUS="$SK/shared/plan_status.py"
FIX="$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json"
export PYTHONDONTWRITEBYTECODE=1

setup() {
    WORK="$(cd "$(mktemp -d)" && pwd -P)"
    mkdir -p "$WORK/bin"
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v python3)" > "$WORK/bin/python3"
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v git)" > "$WORK/bin/git"
    chmod +x "$WORK/bin/python3" "$WORK/bin/git"
    export PATH="$WORK/bin:/usr/bin:/bin"
    unset HERDR_PANE_ID
    REPO="$WORK/repo"
    DWP="$REPO/.dwp"
    PLAN="$DWP/plans/PLAN_001_drill"
    mkdir -p "$REPO/src" "$PLAN/analysis_results"
    printf 'x = 1\n' > "$REPO/src/product.py"
    printf '.dwp/\n' > "$REPO/.gitignore"
    git -C "$REPO" init -q -b main
    git -C "$REPO" add -A
    git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
    printf '# Goal\n\ndrill.\n' > "$PLAN/README.md"
    python3 - "$FIX" "$PLAN/draft.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = 'PLAN_001_drill'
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
    read -r T1 AC1 <<< "$(python3 -c 'import json,sys; t=json.load(open(sys.argv[1]))["tasks"][0]; print(t["id"], t["gate_intent"][0]["criterion"])' "$PLAN/contract.json")"
    cd "$REPO"
}

teardown() {
    rm -rf "$WORK"
    if find "$SK" -name '__pycache__' -o -name '*.pyc' | grep -q .; then
        echo "PACK PURITY VIOLATION: bytecode left inside the shipped pack"
        return 1
    fi
}

# fake_ak VERDICT HEADROOM
fake_ak() {
    printf '{"schema":"capacity-v1","interface":1,"cli":"claude","profile":"@work1","headroom_pct":%s,"binding_window":"5h","resets_at":"2026-12-01T18:00:00Z","verdict":"%s","thresholds":{"low":25,"critical":10},"source":"cache","age_s":42,"leases":1}' "$2" "$1" > "$WORK/capacity.json"
    cat > "$WORK/bin/ak" <<SH
#!/bin/sh
case "\$1" in
  --version) echo "agentkit 1.5.2 (interface 1)" ;;
  capacity) cat "$WORK/capacity.json" ;;
  *) exit 2 ;;
esac
SH
    chmod +x "$WORK/bin/ak"
}

state() {
    python3 "$STATUS" --dwp "$DWP" --json | python3 -c '
import json, sys
p = json.load(sys.stdin)["plans"][0]
print(eval(sys.argv[1]))' "$1"
}

packet() {
    cat <<JSON
{"step": "implementation done, gate not run", "done": ["src/product.py edited"],
 "verified": [], "not_verified": ["$AC1 gate"],
 "next": ["run the $AC1 gate", "complete $T1"],
 "open_asks": [], "decisions": [], "lead": "local:w1:p0", "epoch": 1,
 "from": {"agent": "claude", "vendor": "anthropic", "profile": "@work1", "pane": "w1:p1", "capacity": "critical 8%"}}
JSON
}

@test "drill: critical capacity -> packet -> author refused -> successor accepts -> task completes" {
    # 1. The first agent works on T1.
    python3 "$LEDGER" --plan "$PLAN" start --task "$T1" >/dev/null
    [ "$(state 'p["state"]')" = "in_progress" ]

    # 2. Its account goes critical: the check says hand off.
    fake_ak critical 8
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [[ "$output" == "handoff: capacity_critical"* ]] || false

    # 3. It writes the packet once and stops.
    packet | python3 "$SWARM" handoff write --plan "$PLAN" --task "$T1" --reason capacity_critical --json - >/dev/null

    # 4. The daemon's read surface sees a pending handoff from w1:p1.
    [ "$(state 'p["state"]')" = "pending_handoff" ]
    [ "$(state 'p["handoff"]["from_pane"]')" = "w1:p1" ]
    [ "$(state 'p["handoff"]["reason"]')" = "capacity_critical" ]

    # 5. Hysteresis: the author's pane keeps answering handoff, even if its
    #    account recovered.
    fake_ak ok 64
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [[ "$output" == "handoff:"* ]] || false

    # 6. The author cannot accept its own packet; nothing is recorded.
    run python3 "$SWARM" handoff accept --plan "$PLAN" --pane w1:p1
    [ "$status" -ne 0 ]
    [ "$(state 'p["state"]')" = "pending_handoff" ]

    # 7. A fresh agent in another pane (cold start) accepts it.
    run python3 "$SWARM" handoff accept --plan "$PLAN" --pane w2:p1
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(state 'p["state"]')" = "in_progress" ]
    [ "$(state 'p["handoff"]')" = "None" ]

    # 8. The successor's own capacity is ok, and it finishes the task
    #    through the plan's gate (the packet closed nothing by itself).
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w2:p1
    [[ "$output" == "continue: capacity ok"* ]] || false
    python3 "$LEDGER" --plan "$PLAN" gate --task "$T1" --criterion "$AC1" --json '"python3 -c pass"' >/dev/null
    python3 "$LEDGER" --plan "$PLAN" complete --task "$T1" >/dev/null
    [ "$(state 'p["tasks"]["completed"]')" = "1" ]
}

@test "drill: with no ak the plan never hands off on capacity and reads unknown, not ok" {
    python3 "$LEDGER" --plan "$PLAN" start --task "$T1" >/dev/null
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [[ "$output" == "continue: capacity unknown"* ]] || false
    [ "$(state 'p["state"]')" = "in_progress" ]
}
