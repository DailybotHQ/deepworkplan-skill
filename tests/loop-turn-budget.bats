#!/usr/bin/env bats
# A continue turn costs the router's activation rule plus the next-action
# step's bounded output (tool output, excluded) - not the resume flow
# (docs/evaluations/loop-turn.md). The measurement script reports the
# figure; this test bounds it and keeps it below the resume entry bundle.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
ROUTER="$REPO_ROOT/skills/deepworkplan/SKILL.md"

@test "the router routes a continue prompt to the next-action step" {
    tr '\n' ' ' < "$ROUTER" | tr -s ' ' | grep -qF -- '**A continue prompt** ("the plan tool'"'"'s next-action step") runs `python3 shared/next_action.py --plan <dir> --nudge`; do the one action it prints (`spec/PLAN_STATE.md` §10), not resume'"'"'s assessment.'
}

@test "the loop-turn figure is reported, bounded, and well below the resume entry" {
    run bash "$REPO_ROOT/tests/efficiency/measure-instruction-load.sh" "$REPO_ROOT"
    [ "$status" -eq 0 ]
    loop="$(printf '%s' "$output" | awk '/^loop-turn /{print $2}')"
    resume="$(printf '%s' "$output" | awk '/^resume /{print $2}')"
    [ -n "$loop" ] && [ -n "$resume" ]
    # Measured 12,303 B at this change (router only); headroom stays small so
    # a re-linked companion trips it.
    [ "$loop" -le 12800 ]
    [ $(( loop * 2 )) -lt "$resume" ]
}

@test "the next-action output a turn adds stays small" {
    # A two-task fixture plan's text output; the JSON form is bounded by
    # its schema (20 criteria, 1000-character checks).
    WORK="$(mktemp -d)"; REPO="$WORK/repo"; mkdir -p "$REPO"
    git -C "$REPO" init -q
    PLAN="$REPO/.dwp/plans/PLAN_001_turn"; mkdir -p "$PLAN"
    printf '# Goal\n\nturn.\n' > "$PLAN/README.md"
    python3 - "$REPO_ROOT/tests/fixtures/v7/contract-minimal-v7.json" "$PLAN/draft.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
doc.pop('contract_id', None)
doc['plan'] = 'PLAN_001_turn'
doc['schema'] = 'https://deepworkplan.com/schema/plan-contract/v8.json'
doc['invariants'] = []
for c in doc['acceptance']['criteria']:
    c.pop('control', None)
    c['accepted_evidence'] = ['observed']
json.dump(doc, open(sys.argv[2], 'w'))
PY
    # the verbatim request a v8 materialize requires (create/v6.md)
    mkdir -p "$PLAN/analysis_results" && printf 'bats fixture request\n' > "$PLAN/analysis_results/HUMAN_NOTE.md"
    PYTHONDONTWRITEBYTECODE=1 python3 "$REPO_ROOT/skills/deepworkplan/shared/ledger.py" --plan "$PLAN" materialize --contract "$PLAN/draft.json" --authority bats --mechanism plan_authorship >/dev/null
    bytes="$(PYTHONDONTWRITEBYTECODE=1 python3 "$REPO_ROOT/skills/deepworkplan/shared/next_action.py" --plan "$PLAN" | wc -c | tr -d ' ')"
    rm -rf "$WORK"
    [ "$bytes" -le 600 ]
}
