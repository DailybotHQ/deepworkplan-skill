#!/usr/bin/env bats
# The start brief (guide/swarm.md section 17.6): the fixed text a daemon sends
# to a queued plan's first lead under a launch option the developer set -
# named by flow, never by path, no authority added, approval re-checked at
# the first task start.
bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK="$REPO_ROOT/skills/deepworkplan"

flat() { tr '\n' ' ' < "$1" | tr -s ' '; }

@test "section 17.6 carries the fixed start brief, named by flow" {
    flat "$SK/guide/swarm.md" | grep -qF -- 'Start the Deep Work Plan <plan-dir> in this checkout. Your pane is <pane>. First claim its lead with herdr-peers lead claim --plan <plan>, then run the plan tool'"'"'s next-action step for this plan and carry it on through its execute flow and its gates. If only the developer can unblock it, record the blocker in the plan state and stop.'
}

@test "the brief is a grant only through the developer's daemon start, and approval is re-checked" {
    flat "$SK/guide/swarm.md" | grep -qF -- 'only when the developer started that daemon with the option — that start is the grant'
    flat "$SK/guide/swarm.md" | grep -qF -- 'The plan'"'"'s approval is checked again at its first task start; a brief never stands in for it.'
}

@test "the brief names no pack path" {
    brief="$(sed -n '/^   Start the Deep Work Plan/,/^   ```/p' "$SK/guide/swarm.md")"
    [ -n "$brief" ]
    ! printf '%s' "$brief" | grep -qE '\.py|\.md|shared/|\.\./' || false
}

@test "the herdr addon points launched leads at the start brief" {
    flat "$SK/addons/herdr/SKILL.md" | grep -qF -- '**Launched leads (`--launch`, where the pinned release has it).**'
}
