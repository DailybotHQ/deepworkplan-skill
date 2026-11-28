#!/usr/bin/env bats
# The capacity check runs whenever `ak` is on PATH (guide/swarm.md §17.3):
# execute triggers it on `command -v ak`, not on the agentkit addon flag; it
# is read-only and needs no grant; at `critical` the agent hands itself off,
# and without `ak` capacity stays unknown (continue), never ok. No addon is
# enabled anywhere in these fixtures.
# Every `[[ ]]` ends in `|| false` (bash 3.2 does not errexit on it).
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"
SWARM="$SK/shared/swarm.py"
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
    PLAN="$REPO/.dwp/plans/PLAN_001_capacity"
    mkdir -p "$PLAN/analysis_results" "$REPO/src"
    printf '{"contract_id": "c1", "revision": 1}\n' > "$PLAN/contract.json"
    printf 'x = 1\n' > "$REPO/src/a.py"
    printf '.dwp/\n' > "$REPO/.gitignore"
    git -C "$REPO" init -q -b main
    git -C "$REPO" add -A
    git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init
    cd "$REPO"
}

teardown() { rm -rf "$WORK"; }

# fake_ak VERDICT HEADROOM: an ak 1.5.2 whose own capacity is VERDICT.
fake_ak() {
    printf '{"schema":"capacity-v1","interface":1,"cli":"claude","profile":"@work1","headroom_pct":%s,"binding_window":"5h","resets_at":"2026-12-01T18:00:00Z","verdict":"%s","thresholds":{"low":25,"critical":10},"source":"cache","age_s":42,"leases":1}' "$2" "$1" > "$WORK/capacity.json"
    cat > "$WORK/bin/ak" <<SH
#!/bin/sh
case "\$1" in
  --version) echo "agentkit 1.5.2 (interface 1)" ;;
  capacity) [ "\$2 \$3" = "--self --json" ] || exit 9; cat "$WORK/capacity.json" ;;
  *) exit 2 ;;
esac
SH
    chmod +x "$WORK/bin/ak"
}

flat() { tr '\n' ' ' < "$1" | tr -s ' '; }

@test "execute triggers the capacity check on ak being on PATH, not on the addon flag" {
    flat "$SK/execute/SKILL.md" | grep -qF -- 'read only when `ak` is on `PATH` (`command -v ak`; the capacity check at each task boundary, `../shared/swarm.py capacity`, is read-only and needs no addon or grant)'
    flat "$SK/execute/SKILL.md" | grep -qF -- '(`ak` on `PATH`: the §17 capacity check first)'
    flat "$SK/execute/v6.md" | grep -qF -- '0. **Capacity** (`command -v ak` succeeds — no addon or grant needed: the check only reads)'
    flat "$SK/guide/swarm.md" | grep -qF -- '**When:** whenever `ak` is on `PATH` (`command -v ak`), with or without the agentkit addon'
    run grep -n 'agentkit addon is enabled (capacity\|Capacity\*\* (agentkit addon enabled)' "$SK/execute/SKILL.md" "$SK/execute/v6.md"
    [ "$status" -ne 0 ]
}

@test "the agent hands itself off before the limit; launching a successor stays the lead's or the daemon's" {
    flat "$SK/guide/swarm.md" | grep -qF -- '**Self-handoff before the limit.** At `handoff` an agent hands itself off'
    flat "$SK/guide/swarm.md" | grep -qF -- 'a lead does that under the plan'"'"'s `agent_delegation` grant (§17.6), or a daemon under a launch option the developer set (herdr-peers `autopilot --revive` at the pinned tag)'
}

@test "without ak: continue with capacity unknown, never ok" {
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [ "$status" -eq 0 ]
    [[ "$output" == "continue: capacity unknown: ak not installed"* ]] || false
}

@test "fake ak at critical answers handoff with no addon enabled" {
    fake_ak critical 8
    [ ! -e "$REPO/.dwp/config.json" ]
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [ "$status" -eq 0 ]
    [[ "$output" == "handoff: capacity_critical: 8% headroom"* ]] || false
}

@test "fake ak at low answers prepare, at ok continue" {
    fake_ak low 20
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [[ "$output" == "prepare: capacity_low: 20% headroom"* ]] || false
    fake_ak ok 64
    run python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1
    [[ "$output" == "continue: capacity ok: 64% headroom"* ]] || false
}

@test "the check writes nothing" {
    fake_ak critical 8
    before="$(find "$REPO" -path "$REPO/.git" -prune -o -type f -print | sort)"
    python3 "$SWARM" capacity --plan "$PLAN" --pane w1:p1 >/dev/null
    after="$(find "$REPO" -path "$REPO/.git" -prune -o -type f -print | sort)"
    [ "$before" = "$after" ]
}
