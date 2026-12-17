#!/usr/bin/env bats
# Packaging integrity: only `skills/deepworkplan/` reaches a user's disk.
#
# Every test here runs against an EXPORTED copy of the pack in a scratch
# directory, with no `tests/`, `scripts/`, contributor docs or repository
# checkout anywhere near it — because that is the shape a downstream user
# actually installs. A helper that quietly reaches back into this repository
# works perfectly here and fails for everyone else.
#
# Run with:  bats tests/
# Requires:  bats-core, python3

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    EXPORT="$(mktemp -d)"
    cp -R "$REPO_ROOT/skills/deepworkplan" "$EXPORT/pack"
    find "$EXPORT/pack" -name '__pycache__' -type d -exec rm -rf {} + 2>/dev/null || true
    PACK="$EXPORT/pack"
    WORK="$(mktemp -d)"
}

teardown() {
    rm -rf "$EXPORT" "$WORK" "${FAKEBIN:-}"
}

fixture_plan() {
    cp -R "$REPO_ROOT/tests/fixtures/lite-plan/.dwp" "$WORK/.dwp"
    echo "$WORK/.dwp/plans/PLAN_lite_fixture"
}

@test "the exported pack contains no contributor file" {
    # The ship boundary, checked from the export rather than from prose.
    local strays=""
    for forbidden in tests scripts .github docs CONTRIBUTING.md AGENTS.md; do
        [ -e "$PACK/$forbidden" ] && strays="$strays $forbidden"
    done
    if [ -n "$strays" ]; then
        echo "contributor surface shipped inside the pack:$strays"; return 1
    fi
    # And nothing in the runtime may reference those paths as if they were present.
    local escaped
    escaped="$(grep -rnoE '(^|[^A-Za-z0-9_/-])(tests|scripts)/[A-Za-z0-9_./-]+' \
        "$PACK" --include=*.py --include=*.sh || true)"
    # Prose may legitimately name a TARGET repository's tests/ or scripts/;
    # executable code may not.
    if [ -n "$escaped" ]; then
        echo "runtime code references a contributor path:"; printf '%s\n' "$escaped"; return 1
    fi
}

@test "the read-only checker runs from an export with nothing else present" {
    local plan; plan="$(fixture_plan)"
    [ -d "$plan" ]
    run bash "$PACK/verify/conformance.sh" --plan PLAN_lite_fixture "$WORK"
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"CONFORMANT"* ]]
}

@test "onboarding and verification resolve their working-principles resource from an export" {
    run python3 - "$PACK" <<'PY'
from pathlib import Path
import re
import sys

pack = Path(sys.argv[1]).resolve()
for flow in ('onboard', 'verify'):
    entry = pack / flow / 'SKILL.md'
    links = re.findall(r'\]\(([^)]+working-principles\.md)\)', entry.read_text())
    assert links, f'{flow} cannot discover its working-principles resource'
    for link in links:
        target = (entry.parent / link).resolve()
        assert pack in target.parents, f'{flow} resource escapes the installed pack'
        assert target.is_file() and target.stat().st_size, f'{flow} resource missing'
PY
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the contributor agent entry point stays within budget and its local document links resolve" {
    run python3 - "$REPO_ROOT" <<'PY'
from pathlib import Path
import re
import sys

repo = Path(sys.argv[1])
text = (repo / 'AGENTS.md').read_text()
assert 150 <= len(text.splitlines()) <= 500, 'AGENTS.md exceeds its lean-index budget'
text = re.sub(r'```.*?```', '', text, flags=re.S)
for link in re.findall(r'\]\(([^)]+)\)', text):
    if '://' in link or link.startswith('#'):
        continue
    target = repo / link.split('#')[0]
    assert target.exists(), f'Broken AGENTS.md link: {link}'
PY
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the guarded writer and the completion transaction run from an export" {
    local plan; plan="$(fixture_plan)"
    run python3 "$PACK/shared/update-state.py" "$plan/state.json" \
        --task 1 --status in_progress
    echo "$output"
    [ "$status" -eq 0 ]
    # And the finalizer refuses an unearned publication rather than crashing on
    # a missing contributor file.
    run python3 "$PACK/shared/finalize_plan.py" "$plan" --candidate "$plan/state.json"
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" != *"Traceback"* ]]
    [[ "$output" == *"NOT COMPLETED"* ]]
}

@test "a missing interpreter degrades honestly instead of passing" {
    # The claim in docs/TESTING_GUIDE.md: without a capable interpreter the
    # checker exits non-zero with UNVERIFIED — it never reports a result it did
    # not verify.
    local plan; plan="$(fixture_plan)"
    FAKEBIN="$(mktemp -d)"
    local tool path
    for tool in bash sed awk grep find ls cat tr head tail sort wc dirname \
                basename mktemp rm cp mv git date printf test; do
        path="$(command -v "$tool" 2>/dev/null)" && ln -sf "$path" "$FAKEBIN/$tool"
    done
    [ -x "$FAKEBIN/grep" ] || skip "could not build a python3-free PATH on this host"
    run env PATH="$FAKEBIN" bash "$PACK/verify/conformance.sh" --plan PLAN_lite_fixture "$WORK"
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" == *"UNVERIFIED"* ]]
    [[ "$output" != *"CONFORMANT"* ]]
}

@test "the exported runtime makes no network call" {
    # Static: no runtime helper names a network client or a URL scheme it would
    # fetch. Documentation links are prose and live in .md files.
    local hits
    # Word-boundary, command-position matches only: "in sync with" and
    # "completed_count" must not read as a netcat invocation.
    hits="$(grep -rnE '(^|[^A-Za-z0-9_.])(urllib|httpx|socket\.(socket|create_connection)|curl|wget|netcat)($|[^A-Za-z0-9_])' \
        "$PACK" --include=*.py --include=*.sh || true)"
    hits="$hits$(grep -rnE '^[[:space:]]*(import|from)[[:space:]]+(requests|urllib|http\.client|socket)\b' \
        "$PACK" --include=*.py || true)"
    if [ -n "$hits" ]; then
        echo "runtime code reaches the network:"; printf '%s\n' "$hits"; return 1
    fi
}

@test "published schema snapshots are unchanged and still validate their fixtures" {
  python3 -c 'import jsonschema' 2>/dev/null || skip "jsonschema not installed (CI installs it)"
    # The schemas are a public contract: a plan written against v1 or v2 must
    # keep validating. Compare the exported copies against the committed ones
    # byte for byte, then run the repo's own schema regression.
    local schema
    for schema in "$PACK"/spec/schema/*.json; do
        [ -f "$schema" ] || continue
        diff -q "$schema" "$REPO_ROOT/skills/deepworkplan/spec/schema/$(basename "$schema")"
    done
    run python3 "$REPO_ROOT/scripts/check-schema-contract.py"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the dogfood mirror is byte-identical to the shipped pack" {
    run diff -rq --exclude=__pycache__ \
        "$REPO_ROOT/skills/deepworkplan" "$REPO_ROOT/.agents/skills/deepworkplan"
    echo "$output"
    [ "$status" -eq 0 ]
    # And the lock records the mirror it actually has.
    [ -f "$REPO_ROOT/skills-lock.json" ]
    grep -q 'deepworkplan' "$REPO_ROOT/skills-lock.json"
}

@test "every evidence file published with the pack is sanitized" {
    # tests/reliability/evidence/ ships in the repository (not the pack) and is
    # read by reviewers. An absolute path there leaks a machine layout.
    local leaked
    leaked="$(grep -rlE '/(app|home|Users|root)/' "$REPO_ROOT/tests/reliability/evidence/" || true)"
    if [ -n "$leaked" ]; then
        echo "evidence file(s) contain absolute paths:"; printf '%s\n' "$leaked"; return 1
    fi
    # And each one must record which round it belongs to and its real tree state,
    # so a PASS cannot be read as stronger than the conditions it ran under.
    local f
    for f in "$REPO_ROOT"/tests/reliability/evidence/*.json; do
        python3 - "$f" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for key in ("run_id", "verdict", "round", "tree_state", "oracles"):
    assert d.get(key) is not None, f"{sys.argv[1]}: missing {key}"
assert d["verdict"] in ("PASS", "FAIL"), d["verdict"]
PY
    done
}

@test "ecosystem pins: one tag per product across descriptors and every shipped doc" {
    run python3 - "$REPO_ROOT/skills/deepworkplan" <<'PY'
import json, os, re, sys
pack = sys.argv[1]
text = []
for root, _, files in os.walk(pack):
    for f in files:
        if f.endswith(('.md', '.json')):
            text.append(open(os.path.join(root, f), encoding='utf-8').read())
blob = '\n'.join(text)
problems = []
for key in sorted(os.listdir(os.path.join(pack, 'addons'))):
    path = os.path.join(pack, 'addons', key, 'addon.json')
    if not os.path.isfile(path):
        continue
    prod = json.load(open(path)).get('product')
    if not prod:
        continue
    repo, tag = prod['repo'], prod['tag']
    name = repo.split('/')[1]
    seen = set(re.findall(re.escape(name) + r'@(v\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?)', blob))
    seen |= set(re.findall(r'--branch (v\d+\.\d+\.\d+)\s+https://github\.com/' + re.escape(repo), blob))
    seen |= set(re.findall('`' + re.escape(repo) + r'` `(v\d+\.\d+\.\d+)`', blob))
    stale = sorted(seen - {tag})
    if stale:
        problems.append('%s pinned %s but the pack also names %s' % (repo, tag, stale))
print('\n'.join(problems) or 'ok')
sys.exit(1 if problems else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the pin smoke reads every tag from the descriptors and runs before release" {
    # No second copy of a pin: the script names no product version.
    ! grep -nE 'v[0-9]+\.[0-9]+\.[0-9]+' "$REPO_ROOT/scripts/smoke-ecosystem-pins.sh"
    grep -q 'HOME="$WORK/home"' "$REPO_ROOT/scripts/smoke-ecosystem-pins.sh"
    for wf in auto-release prerelease; do
        grep -q 'run: bash scripts/smoke-ecosystem-pins.sh' "$REPO_ROOT/.github/workflows/$wf.yml"
    done
}

@test "the pin smoke verifies every pin's release SHA256SUMS against the tagged tree" {
    local s="$REPO_ROOT/scripts/smoke-ecosystem-pins.sh"
    grep -qF 'releases/download/${tag}/SHA256SUMS' "$s"
    # one pinned 64-hex digest per pin, compared against the downloaded file
    for k in herdr agentkit devcontainer vim; do
        grep -qE "^ +${k}\) +echo [0-9a-f]{64} ;;" "$s" || { echo "no pinned digest for $k"; return 1; }
    done
    grep -qF 'if digest(sums) != expected:' "$s"
    grep -qF 'verify_sums herdr' "$s"
    grep -qF 'verify_sums vim "$src"' "$s"
    # agentkit and devcontainer share smoke_kit, which verifies after install
    grep -qF 'verify_sums "$key" "$src"' "$s"
    grep -qE '^ +agentkit\) +smoke_kit agentkit ' "$s"
    grep -qE '^ +devcontainer\) +smoke_kit devcontainer ' "$s"
}

@test "install lines pin with the tree-URL form; the ignored @ref shorthand never ships" {
    # skills CLI 1.7.1 ignores the ref of `skills add OWNER/REPO@vX.Y.Z` and
    # installs the default branch (verified 2026-10-09: @v6.1.0 installed
    # 7.0.0). `skills add https://github.com/OWNER/REPO/tree/vX.Y.Z` pins.
    SCAN="$REPO_ROOT/tests/fixtures/pins/scan_install_pins.py"
    run python3 "$SCAN" "$REPO_ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # the scanner itself refuses every unpinned shape
    probe="$(mktemp -d)"
    mkdir -p "$probe/skills"
    cat > "$probe/skills/bad.md" <<'MD'
npx --yes skills add DailybotHQ/x@v1.2.3 --skill x -y
npx --yes skills add <repo>@<tag> --skill x -y
npx --yes skills add https://github.com/DailybotHQ/x --skill x -y
npx --yes skills add "https://github.com/DailybotHQ/x/tree/main" --skill x -y
MD
    run python3 "$SCAN" "$probe" skills
    [ "$status" -eq 1 ] && [ "$(printf '%s\n' "$output" | grep -c 'bad.md')" -eq 4 ] || { echo "$output"; rm -rf "$probe"; return 1; }
    # and so does the published TRUST.md self-audit (grep #5)
    audit="$(sed -n '/^grep -RInE --exclude=TRUST.md --exclude=install-verification.md/,/tag-pinned or package-managed/p' "$REPO_ROOT/skills/deepworkplan/TRUST.md" | sed "s#skills/deepworkplan#$probe/skills#")"
    run bash -c "$audit"
    rm -rf "$probe"
    [ "$(printf '%s\n' "$output" | grep -c 'bad.md')" -eq 4 ] || { echo "$output"; return 1; }
    grep -qF 'skills add https://github.com/DailybotHQ/deepworkplan-skill/tree/' "$REPO_ROOT/skills/deepworkplan/upgrade/SKILL.md"
    grep -qF 'skills@1.11.0 add "https://github.com/DailybotHQ/deepworkplan-skill/tree/${NEW_TAG}"' "$REPO_ROOT/.github/workflows/auto-release.yml"
    # the release workflows pin the skills CLI and pass no --force: skills
    # 1.11.0 (2026-12-14) rejects --force and overwrites an install without it
    ! grep -vE '^ *#' "$REPO_ROOT"/.github/workflows/*.yml | grep -nE 'npx --yes skills add|--force'
}

@test "the pin smoke's SHA256SUMS verifier refuses a wrong digest, escaping paths and tampered files" {
    local s="$REPO_ROOT/scripts/smoke-ecosystem-pins.sh" d v
    d="$(mktemp -d)"
    v="$d/verify.py"
    sed -n '/python3 - "$sums"/,/^PY$/p' "$s" | sed '1d;$d' > "$v"
    [ -s "$v" ]
    mkdir -p "$d/src"
    printf 'ok' > "$d/src/a"
    sha() { python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; }
    good="$(sha "$d/src/a")"
    printf '%s  a\n' "$good" > "$d/sums"
    # a correct file under the pinned digest passes
    python3 -I "$v" "$d/sums" "$d/src" k r t "$(sha "$d/sums")"
    # a digest that is not the pinned one fails before any line is trusted
    run python3 -I "$v" "$d/sums" "$d/src" k r t "$(printf '0%.0s' $(seq 64))"
    [ "$status" -ne 0 ]; [[ "$output" == *"expected"* ]]
    # a name escaping the clone fails, even under the pinned digest
    printf '%s  ../outside\n' "$good" > "$d/sums"
    printf 'ok' > "$d/outside"
    run python3 -I "$v" "$d/sums" "$d/src" k r t "$(sha "$d/sums")"
    [ "$status" -ne 0 ]; [[ "$output" == *"outside the clone"* ]]
    # a tampered file fails
    printf '%s  a\n' "$good" > "$d/sums"
    printf 'tampered' > "$d/src/a"
    run python3 -I "$v" "$d/sums" "$d/src" k r t "$(sha "$d/sums")"
    [ "$status" -ne 0 ]
    rm -rf "$d"
}
