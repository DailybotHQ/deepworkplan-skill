# Changelog

All notable changes to the DeepWorkPlan skill pack are documented in this file.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
the project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

> **This file is bot-owned after launch.** The `auto-release.yml` workflow
> prepends a new section to this file on every release. Do not hand-edit version
> sections or the `version:` fields in SKILL.md — write good conventional
> commits and let the workflow do the bump. See [AGENTS.md](AGENTS.md). The one
> hand-written part is an optional `## [Unreleased]` block above the newest
> version: the next stable release folds its body into its own section.

## [8.2.0] — 2026-12-24

### Changes

- Merge pull request #123 from DailybotHQ/feat/ecosystem-media-vim2
- fix(addon): a corrected delegate keeps its worktree; state every write path
- feat(addon): support coding-agents-kit 1.8, herdr-peers 2.6 and DeepWorkPlan Vim 2
- fix(shared): warn about an installed addon whose interface is not supported

The three products behind the `agentkit`, `herdr` and `vim` addons have new
releases, and this version supports them.

- **Images, audio and follow-up turns through `agentkit`**
  (coding-agents-kit v1.8.0). A plan task that names the files to produce can
  have a Codex account generate them with `ak image` or `ak audio`, and a lead
  can send a correction to a finished delegate with `ak run --resume`. It needs
  a Codex account logged in with ChatGPT; audio also needs the Sound plugin in
  that profile. The kit checks that a file is whole, not that it looks or
  sounds right.
- **DeepWorkPlan Vim v2.0.1**, a new editor with no plugins, under the MIT
  license. It has no plan browser, lanes view or Markdown preview. An agent
  upgrades a version 1 install only after an explicit yes, because its keys,
  settings and plan views do not carry over.
- **Asking a peer for images or audio through `herdr`** (herdr-peers v2.6.0).
  The addon says when a peer is needed, how the request names its files and how
  the reply is checked. herdr-peers moves no file between machines. The helper
  and its autopilot also run natively on Windows (since v2.5.0).
- **Dev containers get these releases** with devcontainer-kit v1.6.0. A
  container rebuilt with it has the new editor.
- **An addon with an incompatible version now says so.** An installed product
  whose interface the pack does not support gave its documented warning only
  when the addon provided abilities; `vim` and `devcontainer` stayed silent.


## [8.1.8] — 2026-12-17

### Changes

- Merge pull request #122 from DailybotHQ/fix/pins-herdr-2.4.3-reviewer-3.4.5-agentkit-1.7.1
- fix(addon): record agentkit v1.7.1 in the SPEC registry entry and versioning section
- fix(addon): pin coding-agents-kit v1.7.1 and devcontainer-kit v1.5.3
- fix(addon): pin herdr-peers v2.4.3 and ai-diff-reviewer v3.4.5


## [8.1.7] — 2026-12-17

### Changes

- Merge pull request #121 from DailybotHQ/fix/pins-agentkit-1.7.0-devcontainer-1.5.2-dailybot-3.25.7
- Merge remote-tracking branch 'origin/main' into fix/pins-agentkit-1.7.0-devcontainer-1.5.2-dailybot-3.25.7
- fix(addon): pin coding-agents-kit v1.7.0, devcontainer-kit v1.5.2 and agent-skill v3.25.7


## [8.1.6] — 2026-12-17

### Changes

- Merge pull request #120 from DailybotHQ/fix/p0-verification-gaps
- ci(release): pin the skills CLI to 1.11.0 and drop --force
- test(ci): create unsigned lightweight tags whatever the global git config says
- fix(shared): judge only observed gate runs and compare checks as shell words
- chore(skill): refresh the dogfood mirror and note the behavior changes
- test(ci): hash with sha256sum where the hermetic PATH has no shasum
- docs(skill): state portability claims with their evidence level
- fix(create): define the review before materialize and require the verbatim request
- fix(shared): never report a v8 plan finished while its Final Review is owed
- fix(shared): bind gate evidence to the contract's declared check

### Behavior changes

- `ledger.py gate` records observed evidence only for the check the task's
  `gate_intent` declares for the criterion (compared as shell words, so only
  whitespace between words may differ). Any other command is refused and
  nothing is recorded, even one in an allowed command class (`python3 -c
  pass` used to close a criterion declared as another check). The rule is now
  normative in `spec/PLAN_STATE.md` (the closed mint rule) and
  `spec/V6_CONTRACT.md`. Conformance fails, and the compliance audit lists
  `gate_runs_not_declared_check`, for a journal that already holds such an
  observed run; sign-offs and imported records are not judged by it.
  Completion does not re-judge runs recorded before this change: they are
  reported, never repaired. Changing a check is a contract amendment.
- A task migrated from v5 whose synthesized check is not a runnable command
  (no recorded gate, or a gate over 200 characters) needs an amendment that
  declares the runnable check before its next gate run.
- For a v8 plan, the next-action step's `done` carries `final_review`
  (`owed` or `recorded`, additive within `dwp-next-action/v1`). While the
  Final Review has not written `analysis_results/SECURITY_REVIEW.md` with no
  unresolved critical finding, `needs` says so. `loop.sh` then runs the agent
  once with a Final Review prompt and exits 7 instead of reporting the plan
  complete if it is still owed. A consumer that validates this output
  against a vendored copy of the earlier v1 schema (closed root object)
  must refresh that copy.
- `materialize` of a v8 contract refuses without
  `analysis_results/HUMAN_NOTE.md` (the verbatim request every plan keeps).
  `create/v6.md` now defines the guided review before materialization and
  the trust-mode pre-authorization.
- The portability claims state evidence per agent: `AGENT_PROTOCOL.md` §2 says
  "designed for" with an evidence column, `docs/COMPATIBILITY.md` adds the
  Fixture-tested level, and the Codex and Cursor rows match their current
  skill support.


## [8.1.5] — 2026-12-07

### Changes

- Merge pull request #119 from DailybotHQ/chore/pins-latest-reviewer-dailybot
- fix(addon): pin coding-agents-kit v1.6.2, devcontainer-kit v1.5.1 and DeepWorkPlan Vim v1.1.4
- fix(addon): pin AI Diff Reviewer v3.4.4, its latest release
- fix(addon): do not present the skill pack version as the Dailybot CLI release
- fix(addon): pin AI Diff Reviewer v3.4.3 and the Dailybot skill v3.25.6
- Merge pull request #118 from DailybotHQ/ci/dogfood-from-pins [skip release]
- docs(ci): the dogfood follows the pack's pins in the editing policy and failure table
- ci(release): vendor dailybot and ai-diff-reviewer at the pack's pins, never latest


## [8.1.4] — 2026-12-06

### Changes

- Merge pull request #117 from DailybotHQ/chore/pin-addon-patches
- fix(shared): count each open delegation as its own owed closure item
- chore(addon): pin herdr-peers v2.4.2 - the wave's final pins
- chore(addon): pin devcontainer-kit v1.5.0
- chore(addon): pin coding-agents-kit v1.6.1 and deepworkplan-vim v1.1.2


## [8.1.3] — 2026-12-06

### Changes

- Merge pull request #116 from DailybotHQ/fix/next-action-needs-and-ready-wording
- fix(shared): name an owed invariant in needs; state where D3-6 stops


## [8.1.2] — 2026-12-06

### Changes

- Merge pull request #115 from DailybotHQ/chore/pin-dailybot-3.25.2
- chore(addon): pin agent-skill v3.25.2


## [8.1.1] — 2026-12-06

### Changes

- Merge pull request #114 from DailybotHQ/feat/autonomy-audit
- fix(shared): close the autonomy gaps an unattended loop could hit
- fix(author): never write the abstract tier as an agent's model
- chore(addon): pin ai-diff-reviewer v3.4.1


## [8.1.0] — 2026-12-06

### Changes

- Merge pull request #113 from DailybotHQ/feat/loop-next-level
- fix(shared): wire the stall rule through every host loop
- fix(shared): address the self-review of the loop surfaces
- feat(shared): run a plan to done inside any host loop
- test(shared): read the nudge file mode portably on Linux and macOS
- ci: cap the grok self-review at 45 turns
- chore(addon): pin deepworkplan-vim v1.1.1, ai-diff-reviewer v3.4.0 and agent-skill v3.25.1
- chore(skill): vendor ai-diff-reviewer v3.4.0 and the Dailybot skill v3.25.1
- fix(addon): fan-out lane ids, failover defaults and class refusals
- feat(addon): adopt coding-agents-kit v1.6.0 and herdr-peers v2.4.0
- fix(shared): next-action never clips a gate command; one sign-off rule
- chore(skill): refresh the dogfood mirror
- docs(skill): stable exit codes and pinning for the plan status surface
- feat(shared): completed is final; a sign-off wait reads blocked_human
- feat(shared): plan status reports the queue with a ready verdict
- feat(shared): plan status lists delegated lanes, open first
- feat(skill): leadership policy in the v8 contract, succession stays runtime
- perf(skill): a continue turn reads the router, not the resume flow
- feat(shared): the stall rule - record a blocker instead of spinning
- feat(skill): a fixed start brief for a daemon-launched first lead
- feat(shared): the next-action step for a looping agent
- feat(skill): name the handoff-write step a daemon or lead can ask for
- feat(shared): plan status reports the fields a loop acts on
- fix(skill): name only released herdr-peers options; strip real paths in plan_status errors
- ci: compile plan_status.py on the documented Python floor
- test(swarm): end-to-end handoff drill on fakes
- feat(resume): a fixed cold start for agents launched by a lead or the daemon
- feat(execute): check own capacity whenever ak is on PATH and hand off before the limit
- feat(create): v8 plans record an Orchestration section
- feat(skill): optional v8 orchestration fields - task routing, worker exhaustion, account pool
- feat(shared): add plan_status.py, a read-only dwp-plan-status/v1 report for daemons


## [8.0.6] — 2026-11-19

### Changes

- Merge pull request #111 from DailybotHQ/chore/pin-dck-1.4.4
- chore(addon): pin devcontainer-kit v1.4.4


## [8.0.5] — 2026-11-19

### Changes

- Merge pull request #110 from DailybotHQ/chore/pin-agentkit-1.5.1
- chore(addon): pin coding-agents-kit v1.5.1


## [8.0.4] — 2026-11-18

### Changes

- Merge pull request #109 from DailybotHQ/chore/pin-dck-1.4.3-herdr-peers-2.2.1
- chore(addon): pin devcontainer-kit v1.4.3 and herdr-peers v2.2.1


## [8.0.3] — 2026-11-17

### Changes

- Merge pull request #108 from DailybotHQ/fix/v8-queue-transitions-and-pins
- chore(addon): pin devcontainer-kit v1.4.2
- fix(shared): the queue refuses transitions its lifecycle does not name; pin devcontainer-kit v1.4.1


## [8.0.2] — 2026-11-17

### Changes

- Merge pull request #107 from DailybotHQ/chore/pin-devcontainer-kit-1.4.0
- test(v8): the loop semantics name Revive beside Appointment
- fix(addon): herdr-peers 2.2.0 version strings; revive in the v8 loop semantics
- chore(addon): pin herdr-peers v2.2.0
- chore(addon): the machine-install recipe checks devcontainer-kit v1.4.0's digest
- Merge main (#106) into chore/pin-devcontainer-kit-1.4.0
- Merge pull request #106 from DailybotHQ/fix/create-v8-journal-line
- chore(addon): pin devcontainer-kit v1.4.0
- fix(verify): the compliance audit reports v8 plans as v8; queue set-state guards the plan id
- docs(spec): a v8 plan writes journal-event/v8; erratum on the frozen contract description


## [8.0.1] — 2026-11-16

### Changes

- Merge pull request #105 from DailybotHQ/chore/pin-vim-1.1.0
- fix(addon): the vim registry record names v1.1.0
- fix(addon): pin deepworkplan-vim v1.1.0; the dogfood lock helper follows skills@1.9.0


## [8.0.0] — 2026-11-16

### Changes

- Merge pull request #104: DWP standard 8.0.0 [graduate]
- fix(spec): one series map everywhere for DWP standard 8.0.0
- docs(skill): the README names v8 the current major line
- Merge main (#103) into feat/dwp-standard-8
- Merge pull request #103 from DailybotHQ/fix/beta-create-budget
- test: the v7 benchmark comment states its case-local stamp
- fix(beta): address the self-review of 9e71f63
- test: provenance is DWP standard 8.0.0 in the dogfood and schema-publication checks
- feat(spec): DWP standard 8.0.0; release workflows check the budgets after the stamp
- test(v7): the benchmark check runs from a release-stamped copy under a pre-release
- fix(beta): the create budget after the release stamp; current addon pins
- Merge pull request #102 from DailybotHQ/chore/pin-herdr-peers-2.1.0
- merge: main (#101, structured blockers) into chore/pin-herdr-peers-2.1.0
- Merge pull request #101 from DailybotHQ/feat/v8-structured-blockers
- chore(addon): pin herdr-peers v2.1.0
- fix(skill): resolve the self-review findings on structured blockers
- feat(skill): structured blockers and the PROGRESS.md header for v8 plans
- Merge pull request #100 from DailybotHQ/fix/queue-append-lead
- test(queue): match the append example across its line continuation
- docs(queue): the append example names --lead; set-lead is a listed writer
- fix(queue): accept $HERDR_PANE_ID in either form; keep the lead-less append as the last resort
- fix(queue): a queued plan names the lead the daemon prompts
- Merge pull request #97 from DailybotHQ/feat/v8-default-generation
- test(v8): the queue-writers assertion follows the spec's sentence
- fix(create): address the self-review of 5026f38
- docs(spec): fold p2M's review of #99 into the v8 line
- merge: main (#98, #99 the v8 narrative) into feat/v8-default-generation
- Merge pull request #99 from DailybotHQ/docs/v8-narrative
- Merge remote-tracking branch 'origin/main' into docs/v8-narrative
- chore(addon): pin herdr-peers v2.0.2
- Merge pull request #98 from DailybotHQ/docs/v8-loop-measurement
- docs(skill): clarify loop authority in router
- merge: main (#96, cli#148 items 3 and 5) into feat/v8-default-generation
- Merge pull request #96 from DailybotHQ/fix/v8-cli148-3-5
- fix(evaluation): report plan no-lead counts
- docs(spec): address loop narrative review
- fix(execute): address the self-review of #97
- fix(shared): name every owner of an unclosed criterion; split the audit wording
- docs(evaluation): measure v8 loop behavior
- fix(shared): guard the parallel_safe overlap check in the self-test; name unclosed criteria's owners
- docs(skill): refresh the generated dogfood mirror
- docs(skill): fit narrative within instruction budgets
- fix(shared): whole-string address and plan-id matches; one ordered generation ladder
- docs(skill): refresh the generated dogfood mirror
- docs(spec): define v8 loop semantics
- Merge remote-tracking branch 'origin/main' into docs/v8-narrative
- Merge remote-tracking branch 'origin/main' into feat/v8-default-generation
- Merge pull request #94 from DailybotHQ/feat/v8-line
- chore(addon): pin herdr-peers v2.0.1
- test: the generation wording fits the create budget; delegation names v8
- feat(create)!: new plans are plan-contract/v8; the flows write the plan queue
- fix(v8): address the self-review of #94
- docs(skill): align the v8 methodology narrative
- test(v7): the delegation refusal names v7 and later plans
- test(v8): the v8 contract generation end to end; v8 plans materialize
- merge: main (7.12.2: herdr protocol 2) into feat/v8-line
- wip(v8): contract review fixes (H1 ladder, M1 address form, M2 defaults + LOOP_ENGINEERING spec, L1 early return; 499/533)
- fix(v8): publish the plan-contract/v8 schema snapshot and refresh the mirror
- fix(v8): address the cross-review of the queue writer (p2M) and the CI findings
- fix(v8): drop the bytecode my syntax check committed into the pack
- feat(v8): the plan queue writer (dwp-queue-v1) and the two verified cli#148 fixes


## [8.0.0-beta.1] — 2026-11-16 (pre-release)

### Changes

- Merge pull request #102 from DailybotHQ/chore/pin-herdr-peers-2.1.0
- merge: main (#101, structured blockers) into chore/pin-herdr-peers-2.1.0
- Merge pull request #101 from DailybotHQ/feat/v8-structured-blockers
- chore(addon): pin herdr-peers v2.1.0
- fix(skill): resolve the self-review findings on structured blockers
- feat(skill): structured blockers and the PROGRESS.md header for v8 plans
- Merge pull request #100 from DailybotHQ/fix/queue-append-lead
- test(queue): match the append example across its line continuation
- docs(queue): the append example names --lead; set-lead is a listed writer
- fix(queue): accept $HERDR_PANE_ID in either form; keep the lead-less append as the last resort
- fix(queue): a queued plan names the lead the daemon prompts
- Merge pull request #97 from DailybotHQ/feat/v8-default-generation
- test(v8): the queue-writers assertion follows the spec's sentence
- fix(create): address the self-review of 5026f38
- docs(spec): fold p2M's review of #99 into the v8 line
- merge: main (#98, #99 the v8 narrative) into feat/v8-default-generation
- Merge pull request #99 from DailybotHQ/docs/v8-narrative
- Merge remote-tracking branch 'origin/main' into docs/v8-narrative
- chore(addon): pin herdr-peers v2.0.2
- Merge pull request #98 from DailybotHQ/docs/v8-loop-measurement
- docs(skill): clarify loop authority in router
- merge: main (#96, cli#148 items 3 and 5) into feat/v8-default-generation
- Merge pull request #96 from DailybotHQ/fix/v8-cli148-3-5
- fix(evaluation): report plan no-lead counts
- docs(spec): address loop narrative review
- fix(execute): address the self-review of #97
- fix(shared): name every owner of an unclosed criterion; split the audit wording
- docs(evaluation): measure v8 loop behavior
- fix(shared): guard the parallel_safe overlap check in the self-test; name unclosed criteria's owners
- docs(skill): refresh the generated dogfood mirror
- docs(skill): fit narrative within instruction budgets
- fix(shared): whole-string address and plan-id matches; one ordered generation ladder
- docs(skill): refresh the generated dogfood mirror
- docs(spec): define v8 loop semantics
- Merge remote-tracking branch 'origin/main' into docs/v8-narrative
- Merge remote-tracking branch 'origin/main' into feat/v8-default-generation
- Merge pull request #94 from DailybotHQ/feat/v8-line
- chore(addon): pin herdr-peers v2.0.1
- test: the generation wording fits the create budget; delegation names v8
- feat(create)!: new plans are plan-contract/v8; the flows write the plan queue
- fix(v8): address the self-review of #94
- docs(skill): align the v8 methodology narrative
- test(v7): the delegation refusal names v7 and later plans
- test(v8): the v8 contract generation end to end; v8 plans materialize
- merge: main (7.12.2: herdr protocol 2) into feat/v8-line
- wip(v8): contract review fixes (H1 ladder, M1 address form, M2 defaults + LOOP_ENGINEERING spec, L1 early return; 499/533)
- fix(v8): publish the plan-contract/v8 schema snapshot and refresh the mirror
- fix(v8): address the cross-review of the queue writer (p2M) and the CI findings
- fix(v8): drop the bytecode my syntax check committed into the pack
- feat(v8): the plan queue writer (dwp-queue-v1) and the two verified cli#148 fixes


## [7.12.2] — 2026-11-16

### Changes

- Merge pull request #95 from DailybotHQ/fix/herdr-protocol-2
- ci: ignore youtube.com in the link check (second 429 rate-limit this cycle)
- fix(addon): the SPEC detection rule speaks the accepted set
- fix(addon): the instruction path and the pin smoke accept protocol 2
- fix(addon): accept herdr-peers protocol 1 and 2; pin v2.0.0 (the silent-abilities regression)


## [7.12.1] — 2026-11-16

### Changes

- Merge pull request #93 from DailybotHQ/feat/plan-loop
- fix(skill): make the dogfood lock self-consistent after the 7.12.0 merge
- Merge remote-tracking branch 'origin/main' into feat/plan-loop
- chore(addon): pin coding-agents-kit v1.4.0 (ak update ships)
- fix(addon): accept the schema herdr-peers 1.3.x actually emits


## [7.12.0] — 2026-11-16

### Changes

- Merge pull request #91 from DailybotHQ/feat/plan-loop
- fix(skill): refresh the dogfood mirror after the TRUST count fix
- chore(addon): pin herdr-peers v1.3.1 (the loop patch line) before 7.12.0
- fix(addon): align the loop PR with the herdr-peers 1.3.0 interfaces
- fix(addon): satisfy the claims, hygiene and budget gates on the loop PR
- chore: drop the compiled pyc that slipped into the herdr addon scripts
- feat(addon): register plans with the herdr-peers loop and ship the Dailybot notifier


## [7.11.0] — 2026-11-16

### Changes

- Merge pull request #88 from DailybotHQ/fix/v7-hardening-series
- Revert "feat(skill): proportion before allocation in the live create path; lockfiles as shared interfaces"
- fix(skill): make the dogfood lock self-consistent after the merge
- fix(skill): restore the lock to main's vendored entries and re-derive the merged tree's hash
- Merge remote-tracking branch 'origin/main' into fix/v7-hardening-series
- feat(skill): proportion before allocation in the live create path; lockfiles as shared interfaces
- fix(shared): resolve the local review's warnings on the hardening series
- docs(skill): replace the README tagline with the comprehension-test winner
- chore(skill): refresh the deepworkplan dogfood mirror
- ci: compile the compliance audit on the documented Python floor
- fix(create): keep the Lite create bundle inside its instruction budget
- chore(skill): refresh the deepworkplan dogfood mirror
- docs(docs): state durability and token claims precisely in the pack docs
- docs(docs): preregister the plan-mode versus DWP Lite study (design only)
- feat(verify): add a read-only compliance audit of finished plans
- docs(docs): publish the three-arm fresh-agent benchmark with its limits
- docs(create): add the how-smuggling question and promote stable behavior
- docs(create): keep every request verbatim and name the binding text
- feat(shared): warn when parallel_safe siblings share a surface or interface
- fix(shared): surface the §5.1.4 seeded-defect rule at task completion
- test: make the negative assertions in the new suites effective
- fix(shared): warn before a dirty start voids every control pair
- fix(create): keep the small-work protection beside the micro exception
- fix(create): follow spec §11 for micro-tier requests
- docs(spec): define harness and plan durability precisely
- docs(adr): record methodology identity and positioning (ADR 0006)


## [7.10.2] — 2026-11-15

### Changes

- Merge pull request #90 from DailybotHQ/ci/auto-release-tag-push
- chore(addon): bump the herdr pin to herdr-peers v1.2.2
- fix(addon): move the addon test pin constants with the ecosystem bump
- chore(addon): bump ecosystem pins (agentkit v1.2.0, vim v1.0.1, devcontainer v1.1.2)
- fix(ci): retry the release tag push to absorb transient rejections


## [7.10.1] — 2026-11-15

### Changes

- Merge pull request #89 from DailybotHQ/chore/herdr-peers-1.2.1
- chore(addon): pin the herdr addon to herdr-peers v1.2.1


## [7.10.0] — 2026-10-26

### Changes

- Merge pull request #87 from DailybotHQ/feat/decision-debates
- fix(addon): resolve the five self-review warnings on decision debates
- fix(addon): close the decision-debates consent gap found in the local review
- docs: document decision debates and refresh the dogfood copy
- test: pin the decision-debates contract
- docs(addon): describe decision debates in the herdr offer, skill and example
- fix(addons): pin the Dailybot skill at v3.23.20, the vendored release
- feat(execute): run a listed decision task as a herdr-peers decide debate
- feat(create): plan consequential decisions as debate tasks when herdr is enabled
- feat(addon): specify decision debates as the herdr addon's default decision mode
- feat(shared): add the decisions.debate policy to the configuration file

### Decision debates by default (herdr addon)

With the herdr addon enabled and herdr-peers 1.1.0 or later in use, a v7
plan now settles each **consequential decision** — two viable options with
materially different outcomes, hard to reverse or cross-cutting, settled by
nothing in the repository — through a herdr-peers *decide* debate instead of
one agent's judgment:

- `create` plans each one as a decision task, listed in the plan for
  approval with its question, options, shape (Quick by default) and seat cap
  (`create/decisions.md`).
- `execute` leads the debate without voting, journals every seat as a
  read-only delegation before its ask, writes `DECISION.md` and records the
  choice in `PROGRESS.md` (`execute/debate.md`).
- Nothing changes without Herdr: every precondition missing, or a failed
  debate, falls back to the agent's own decision record and never blocks.
  Turn the default off with `config.py decisions debate off` (the new
  `decisions` key, `spec/CONFIG.md` §3b). Normative rule: herdr `SPEC.md`
  §6.4.


## [7.9.0] — 2026-10-25

### Changes

- Merge pull request #86 from DailybotHQ/feat/herdr-peers-1.1.0
- docs(herdr): name v1.1.0 in the ADDONS.md herdr section opening
- docs(herdr): describe the released herdr-peers v1.1.0 debates and verify its digest
- fix(herdr): install herdr-peers v1.1.0 with the tree-URL pin
- fix(addons): pin the AI Diff Reviewer at v3.3.16, the vendored release
- ci: run the python 3.9 floor job on ubuntu-24.04
- feat(herdr): pin herdr-peers v1.1.0 and document debates


## [7.8.1] — 2026-10-14

### Changes

- Merge pull request #85 from DailybotHQ/fix/pin-agentkit-1.0.1
- fix(addon): pin coding-agents-kit v1.0.1 and devcontainer-kit v1.0.1


## [7.8.0] — 2026-10-13

### Changes

- Merge pull request #84 from DailybotHQ/feat/ecosystem-1.0-pins
- fix(addon): machine-installs verifies the v1.0.0 SHA256SUMS digests
- feat(addon): pin the ecosystem 1.0 releases

### Ecosystem 1.0

Every product the pack integrates has reached its first stable release, each
committing its public interface to semantic versioning. The pack pins all of
them at `v1.0.0`; no interface number changes, so no addon contract moves.

- **agentkit** → coding-agents-kit `v1.0.0` (interface 1; `SHA256SUMS`
  `8995e737…`, tag commit `57b82fa`).
- **herdr** → herdr-peers `v1.0.0` (protocol 1; `SHA256SUMS` `11634ef2…`,
  tag commit `3bf118d`); `herdr-peers --version` reports
  `herdr-peers 1.0.0 (protocol 1)`.
- **devcontainer** → devcontainer-kit `v1.0.0` (interface 2; `SHA256SUMS`
  `060d16db…`, tag commit `29b9533`); its image bakes coding-agents-kit,
  herdr-peers and deepworkplan-vim `v1.0.0`.
- **vim** → deepworkplan-vim `v1.0.0` (surface interface 1; `SHA256SUMS`
  `aa8e80f1…`, tag commit `f0929f9`).
- **ai-diff-reviewer** → `v3.3.14` and **dailybot** → agent-skill `v3.23.17`:
  the documented pins and the vendored dogfood copies (byte-identical to the
  tags, `skills-lock.json` updated).

`scripts/smoke-ecosystem-pins.sh` carries the four new `SHA256SUMS` digests.


## [7.7.1] — 2026-10-13

### Changes

- Merge pull request #83 from DailybotHQ/fix/swarm-hysteresis-identity
- fix(addon): pin devcontainer-kit v0.3.7 (herdr-peers v0.3.2, ak v0.7.1 baked in)
- fix(addon): pin coding-agents-kit v0.7.1
- fix(addon): pin devcontainer-kit v0.3.6
- fix(shared): --by is a record, never an identity; pipefail guard accepts set -euo
- fix(addon): pin coding-agents-kit v0.7.0
- fix(shared): normalize pane identity; refuse packets with no author pane
- fix(test): oracle commitments dump runs without a lab root; 7.7.1 learnings
- ci: run the bats step with pipefail; align the reviewer and Dailybot pins
- fix(shared): swarm hysteresis keys on a real caller identity

### Fixes

- `swarm.py` hysteresis keys on a real identity: a caller whose pane is
  unknown fails closed (`handoff` while a packet is pending), `handoff write`
  refuses a packet without `from.pane`, and `handoff accept` refuses the
  packet's own author and an unknown caller (`--pane`, else `$HERDR_PANE_ID`;
  `--by` only records who accepted). A full address is compared as its pane,
  and a packet written without `from.pane` is refused at accept and holds
  every caller at `handoff`.
- CI's bats step runs with `pipefail`; it had stayed green through failing
  tests. The two it hid are fixed: the ai-diff-reviewer and Dailybot pins now
  match their vendored copies (v3.3.12, v3.23.15), and the evaluation
  scorer's `--dump-oracle-commitments` no longer requires a lab directory that
  exists only in a git-ignored `.dwp/`.

- Pin coding-agents-kit `v0.7.1`: Antigravity quota in `ak usage` (and so in
  `ak capacity` / `ak pick`) where its login file is readable, every account of
  every CLI listed in `ak usage`, and a profile's suffixed credential variable
  counted as its login.
- Pin devcontainer-kit `v0.3.7`: coding-agents-kit `v0.7.1` and herdr-peers
  `v0.3.2` baked in (lanes inside a container get notices and lead records),
  the antigravity kind, a per-developer choice of CLIs, and non-shared
  profiles on the agents volume.

### Learnings

- **A gate that cannot fail is not a gate.** `bats tests/ | tee` ran in a
  shell without `pipefail`, so the pipeline's status was `tee`'s and failing
  tests left CI green; a guard test now fails if `pipefail` is removed.
  Evidence: CI on main printed `not ok` lines and passed (the quality bar's
  "gates are hypotheses", learning F1).
- **Run the suite from a fresh clone.** A test passed only in the author's
  checkout because it read state from the git-ignored `.dwp/`; every fresh
  clone failed it. Evidence: reproduced in a fresh clone at 782e1e7; now
  covered by a regression that runs from a copy with no `.dwp/`.


## [7.7.0] — 2026-10-12

### Changes

- Merge pull request #82 from DailybotHQ/feat/swarm-autonomy
- fix(addon): pin herdr-peers v0.3.2
- fix(shared): drill round-2 hardening — packet repo, export usage, §17 rules
- fix(test): measurement script no longer fails on sort's broken pipe
- fix(addon): pin coding-agents-kit v0.6.1 and herdr-peers v0.3.1
- fix(shared): hysteresis binds the packet's author; §17 drill round-1 fixes
- fix(addon): pin coding-agents-kit v0.6.0 and herdr-peers v0.3.0
- docs(skill): §17.2 — every herdr-peers call, check included, passes the lane's pane
- fix(execute): never overwrite a pending packet; resume checks packets first
- fix(shared): resolve the local review — stale packets, ordering, never-block wording
- ci(release): fold an Unreleased block into the release section; Learnings for 7.7.0
- fix(shared): an untouched earlier view render is machine output, not a human edit
- feat(addon): agentkit capacity and leases; herdr notices and leadership
- feat(execute): capacity check at each task boundary; resume reads a pending packet first
- feat(skill): the quality bar — gates are hypotheses, verified not asserted
- feat(skill): escalation taxonomy C1-C7 — decide and record everything else
- feat(docs): add Guide §17 Swarm autonomy and route it on its trigger
- feat(shared): add swarm.py — own-capacity decision and the handoff packet

### Swarm autonomy

- Guide §17 *Swarm autonomy* (`guide/swarm.md`): roles, the capacity loop,
  handoff packets, lead succession with epochs and fencing, lane-to-lane asks,
  escalation per chain, the release train, the record and how to drill it.
- `shared/swarm.py`: `capacity` (continue / prepare / handoff over
  coding-agents-kit `ak capacity`) and `handoff write|accept|show` with the
  `dwp-handoff-v1` schema.
- AGENT_PROTOCOL §7.5 escalation taxonomy (C1–C7) and the quality bar
  (DWP_SPECIFICATION §5.1.4).
- Pins: coding-agents-kit `v0.6.1` (`ak capacity`, usage cache, `ak lease`;
  the patch fixes Codex lanes' `--self`, own-lease counting with `--reuse`
  and account resolution found by the live drill) and herdr-peers `v0.3.2`
  (notices, the per-plan lead record, `usage_limit`
  screens; the patches make lead changes succeed past closed panes, accept
  `status --pane` and `lead show --pane`, resolve a `DWP_PLAN` plan id, and
  keep a lead record's repository root local), each with its release
  `SHA256SUMS` digest.
- Known limitation: the v7 journal has no dedicated event for a lane handoff
  or a lead succession (recorded as a cancelled delegation plus an
  observation); dedicated shapes are a follow-up.

### Learnings

What 313 executed plans in 23 repositories taught the methodology (evidence
abstracted; the count is how many of six independent audits saw it, or the
measured share in the plans read):

- **Gates are hypotheses** — a new gate is shown to fail before it is trusted;
  vacuous passes fail; compare with the base branch. Evidence: green gates over
  broken deliverables in 6/6 audits (self-grep gates, `| tail` without
  `pipefail`, tests that could not fail).
- **Measure first** — task 1 of a fix or audit verifies the premise and the
  measuring tool. Evidence: test-bed and service audits; one gate went from
  990 s to 391 s by measuring before changing.
- **Review before the irreversible step; prefer an independent reviewer.**
  Evidence: 4/6 audits; seven post-review patch releases; an independent
  reviewer found 2 critical and 4 high findings where the self-review found no
  critical one.
- **A live lead and a formal lane contract** (brief = common rules + per-lane
  notes, a plan per lane, a fixed milestone vocabulary with a capacity line).
  Evidence: orchestrators that paused for a human relay stalled (4 of 8 never
  ran their finals); a live-lead swarm closed in a day.
- **Hand off before the limit; succession with epochs and fencing; one executor
  per plan.** Evidence: account limits and lead loss were the largest swarm
  failures (most cells of one pilot invalidated by quota; asks to a dead lead
  unanswered for hours; this release's own planning lead stopped on quota).
- **Escalation taxonomy — decide and record everything else; batch the
  questions.** Evidence: in one audit 19 stops were necessary, 8 avoidable and 2
  missed.
- **Autonomy never closes a human gate or overrides the developer's literal
  words; authority is not transitive.** Evidence: a self-signed human review and
  a decision taken against the request under "be autonomous"; lanes that asked
  their own human after a relayed approval lost hours (3/6 audits).
- **Record the swarm in the parent journal.** Evidence: one hub recorded 0
  delegation events against 31 asks.
- **Pins are data.** Evidence: 3/6 audits; seven pin-only amendments and a
  two-hour refusal loop.
- **Verbatim human authority in the plan folder; relayed authority marked.**
  Evidence: 56 human notes found only in scratch space (3/6 audits).
- **Generated-view reconciliation fixed** (`shared/views.py`): an untouched
  earlier render is machine output, and a reconciliation is recorded as the
  agent's action under the named authority. Evidence: 27–50 % of journal
  events in v6 plans were reconciliations attributed to a human.
- **Scoped staging and scoped external data** — stage by path, never a blanket
  `git add -A`; external test data by recorded ID only. Evidence: one test-bed
  audit.
- **Declared gate environment; environment failures are blockers, never
  passes or blamed on the change.** Evidence: 5/6 audits.
- **Integrate, then tag.** Evidence: 3–7 releases per ecosystem plan, about 12
  in one day, from tag → live failure → patch (3/6 audits).
- **Promote load-bearing helpers on second use.** Evidence: 5/6 audits.
- **Lean evidence** — reports and pointers, never products or dependency trees
  in `analysis_results/`. Evidence: 4/6 audits, up to 9.4 GB in one lab.
- **Records coherence at close.** Evidence: records disagreed in 6/6 audits
  (9 of 13 hub ledgers, 31 of 70 product plans).
- **Merge authority declared per repository; never an admin merge.** Evidence:
  5 admin merges against the stated rule.
- **Coordination hygiene** — the lead notice is the single current-state
  broadcast (no ACKs), named locks for shared resources, the non-blocking gap
  protocol. Evidence: ACK storms, stale freezes and two agents on one plan
  (3/6 audits).


## [7.6.3] — 2026-10-12

### Changes

- Merge pull request #81 from DailybotHQ/fix/pins-ak-052-hp-023-dck-033
- fix(addon): map unroutable asks onto collect and never-block
- fix(addon): pin devcontainer-kit v0.3.5 and document workspace satellites
- fix(addon): pin coding-agents-kit v0.5.3; document dck v0.3.4 and legacy herdr-peers replies
- fix(addon): keep the --pane floor and name the profile on every ak run
- fix(addon): pin coding-agents-kit v0.5.2, herdr-peers v0.2.3 and devcontainer-kit v0.3.3


## [7.6.2] — 2026-10-12

### Changes

- Merge pull request #80 from DailybotHQ/fix/pins-ak-051-dck-032
- fix(addon): scope the no-host-ssh rules to what the devcontainer addon proposes
- fix(addon): pin coding-agents-kit v0.5.1 and devcontainer-kit v0.3.2


## [7.6.1] — 2026-10-12

### Changes

- Merge pull request #79 from DailybotHQ/fix/herdr-peers-0.2.2-dck-0.3.1
- fix(addons): pin herdr-peers v0.2.2 and devcontainer-kit v0.3.1; Codex lanes pass --pane


## [7.6.0] — 2026-10-11

### Changes

- Merge pull request #78 from DailybotHQ/feat/agent-orchestra
- fix(onboard): accepting an available tool records it; stamp versionless entries
- fix(onboard): a hand-written dev container is an offer unless the addon is enabled
- docs(onboard): name only chosen CLIs in dck examples; refine recorded dck gates
- fix(onboard): scope the addon plan to its triggers; no record for an unchosen tool
- fix(onboard): pending is what the repository uses; offers are separate; verified kit installs
- fix(onboard): only a hand-written dev container is reconcile; upgrades offer only addons in use
- feat(onboard): detect every addon, upgrade the ones you use, offer the ones that fit
- feat(addons): pin devcontainer-kit v0.3.0, ai-diff-reviewer v3.3.9 and Dailybot v3.23.12
- feat(addons): pin coding-agents-kit v0.5.0, herdr-peers v0.2.1 and deepworkplan-vim v0.7.0
- fix(onboard): a recorded newer install is done; conditional dck flags; stale pins
- fix(docs): no agent answers a permission prompt; version-gate the new kit commands
- docs(skill): README leads with all-addons onboarding and orchestration at scale
- feat(onboard): install or upgrade every addon, ending in the full dev-container stack
- feat(docs): teach orchestration at scale — lanes, accounts, unattended launch
- fix(addon): align the reviewer and Dailybot pins with the vendored copies


## [7.5.1] — 2026-10-11

### Changes

- Merge pull request #77 from DailybotHQ/fix/dck-v0.2.11
- fix(addons): pin devcontainer-kit v0.2.11 and the vendored addon versions


## [7.5.0] — 2026-10-11

### Changes

- Merge pull request #76 from DailybotHQ/feat/agentkit-v0.4.0-dck-v0.2.10
- feat(addons): pin coding-agents-kit v0.4.0 (ak usage) and devcontainer-kit v0.2.10


## [7.4.0] — 2026-10-11

### Changes

- Merge pull request #75 from DailybotHQ/feat/dck-v0.2.9-app-layout
- feat(addons): pin devcontainer-kit v0.2.9 (App layout, every pane in the app path)


## [7.3.3] — 2026-10-11

### Changes

- Merge pull request #74 from DailybotHQ/fix/dck-v0.2.8
- fix(addons): pin devcontainer-kit v0.2.8 (SSH agent in Herdr panes) and the vendored addon versions


## [7.3.2] — 2026-10-11

### Changes

- Merge pull request #73 from DailybotHQ/fix/dck-v0.2.7
- fix(addons): pin devcontainer-kit v0.2.7 (Claude Code starts on first run) and the vendored addon versions


## [7.3.1] — 2026-10-11

### Changes

- Merge pull request #72 from DailybotHQ/fix/dck-v0.2.6
- fix(addons): pin devcontainer-kit v0.2.6 (replies route across containers) and align vendored addon pins


## [7.3.0] — 2026-10-11

### Changes

- Merge pull request #71 from DailybotHQ/fix/smoke-pins-sums
- fix(release): pin SHA256SUMS digests for devcontainer-kit v0.2.5 and deepworkplan-vim v0.6.0
- Merge pull request #70 from DailybotHQ/feat/dck-v0.2.3-mesh-pins
- feat(addons): pin devcontainer-kit v0.2.5 (executable install.sh)
- feat(addons): pin devcontainer-kit v0.2.4 (agent mesh) and deepworkplan-vim v0.6.0


## [7.2.0] — 2026-10-11

### Changes

- Merge pull request #69 from DailybotHQ/feat/v7-1-5-autonomy-fixes
- test: migrated plans re-gate the broken task before continuing; keep the README pin
- docs: keep README and SECURITY free of a hand-written current release
- docs(docs): refresh stale version references and complete the sub-skill list
- docs: correct addon counts, add the address-review capability and document hermetic test runs
- test: skip cleanly without PyYAML/jsonschema and isolate machine-wide agents (X-6)
- feat(shared): ledger start refuses a task with unmet prerequisites (X-3)
- feat(shared): config.py benchmark setter and correct observed addon versions (X-2)
- feat(shared): benchmark and learnings measure v7 plans (X-1)


## [7.1.4] — 2026-10-10

### Changes

- Merge pull request #68 from DailybotHQ/feat/devcontainer-kit-v0.2.2
- fix(addon): disclose the ssh_host_config public-key copy at the devcontainer offer
- fix(addon): pin devcontainer-kit v0.2.2 and document git over SSH with your own aliases


## [7.1.3] — 2026-10-10

### Changes

- Merge pull request #62 from DailybotHQ/dependabot/github_actions/softprops/action-gh-release-3
- ci: bump softprops/action-gh-release from 2 to 3


## [7.1.2] — 2026-10-10

### Changes

- Merge pull request #67 from DailybotHQ/fix/agentkit-readonly-delegates-ask
- fix(addon): state the read-only --ask rule on every agentkit launch surface
- Merge remote-tracking branch 'origin/main' into fix/agentkit-readonly-delegates-ask
- docs(release): describe the release-commit mirror refresh in the review extension, PUBLISHING and the lock helper
- fix(addon): launch read-only agentkit delegates with --ask


## [7.1.1] — 2026-10-10

### Changes

- Merge pull request #66 from DailybotHQ/ci/release-refreshes-dogfood-mirror
- ci(release): refresh the dogfood mirror inside the release commit


## [7.1.0] — 2026-10-10

### Changes

- Merge pull request #65 from DailybotHQ/feat/addons-autonomy-dockerfile
- fix(addon): pin devcontainer-kit v0.2.1, the security release that retires v0.2.0
- ci(scripts): verify each pinned release's SHA256SUMS in the ecosystem pin smoke
- fix(addon): address the AI Diff Reviewer findings on the autonomy wording
- fix(addon): align the devcontainer addon with the released devcontainer-kit v0.2.0
- docs: register the new addon pins and posture in the testing and security guides
- feat(addon): vim pins deepworkplan-vim v0.5.1
- feat(addon): devcontainer pins devcontainer-kit v0.2.0 and offers dck-dockerfile
- feat(addon): agentkit pins coding-agents-kit v0.3.0 with autonomy by default
- chore(skill): refresh the dogfood mirror to the 7.0.1 stamp


## [7.0.1] — 2026-10-09

### Changes

- fix(skill): pin installs with the tree-URL form; v7.0.0 Final Review (#64)
- fix(skill): resolve the Final Review local-review findings - Task 13 of PLAN_005_v7_final_release
- fix(skill): pin every install with the tree-URL form the skills CLI honours - Task 13 of PLAN_005_v7_final_release


## [7.0.0] — 2026-10-09

### Changes

- feat(skill)!: DeepWorkPlan v7.0.0 — fixes from the beta field report (#63) [graduate]
- fix(shared): resolve the pre-merge local review findings - Task 12 of PLAN_005_v7_final_release
- docs(skill): label the v7 surface stable for the 7.0.0 release - Task 12 of PLAN_005_v7_final_release
- test(skill): verify a repository holding v5, v6 and v7 plans in one run - Task 11 of PLAN_005_v7_final_release
- chore(skill): pin the final ecosystem tags and review the plan range - Task 10 of PLAN_005_v7_final_release
- feat(skill): a short v7 upgrade path for onboarded repos, a delegator drift report, version discovery - Task 9 of PLAN_005_v7_final_release
- fix(shared): gates in containers, honest reuse, a quiet start and a deterministic projection - Task 8 of PLAN_005_v7_final_release
- feat(shared): a machine-readable host capability record; vim without its surface is reported - Task 7 of PLAN_005_v7_final_release
- feat(shared): a shared addon registry, notes for deferred installs, back-filled on upgrade - Task 6 of PLAN_005_v7_final_release
- feat(shared): plan-scoped invariants gate completion; ledger.py amend is one resumable amendment - Task 5 of PLAN_005_v7_final_release
- fix(shared): contract validation catches what the gate runner refuses - Task 4 of PLAN_005_v7_final_release
- feat(skill): human sign-off closes asserted criteria, with an explicit authority marker - Task 3 of PLAN_005_v7_final_release
- fix(verify): judge v6/v7 plans by their own records - Task 2 of PLAN_005_v7_final_release
- chore(repo): apply the public repository standard (ecosystem A3) (#61) [skip release]
- fix(repo): resolve the Final Review local-review findings - Task 4 of PLAN_004_public_repository_standard
- chore(repo): verify the GitHub settings of the public repository standard - Task 3 of PLAN_004_public_repository_standard
- ci(release): publish the CHANGELOG section as the release notes - Task 2 of PLAN_004_public_repository_standard
- docs(repo): add the public repository standard community files - Task 1 of PLAN_004_public_repository_standard
- fix(skill): resolve the v7 Final Review findings (#60) [skip release]
- fix(skill): resolve the Final Review local-review findings - Task 18 of PLAN_003_v7_beta_ecosystem_addons
- docs(skill): index the v7 surface in the contributor guide - Task 18 of PLAN_003_v7_beta_ecosystem_addons
- chore(skill): refresh the dogfood mirror to 7.0.0-beta.1 - Task 18 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill)!: DeepWorkPlan v7 — addon registry, descriptors, abilities, v7 delegation records and ecosystem integrators (#59) [skip release]
- fix(shared): never label a pre-release pack as a release in benchmark records - Task 16 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): pin the ecosystem products to their released tags and smoke them - Task 15 of PLAN_003_v7_beta_ecosystem_addons
- fix(skill): harden the v7 surface and add the public-hygiene check - Task 14 of PLAN_003_v7_beta_ecosystem_addons
- docs(skill): document the v7 surface and set the DWP standard to 7.0.0 - Task 13 of PLAN_003_v7_beta_ecosystem_addons
- ci(release): add a manual pre-release channel that never moves the stable line - Task 12 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons)!: rewrite the devcontainer addon as a vendor-neutral devcontainer-kit integrator - Task 11 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons)!: rewrite the herdr addon as a thin integrator of herdr-peers - Task 10 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): add the agentkit addon as the headless delegation transport - Task 9 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill): wire delegation into create, execute, status and verify - Task 8 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill)!: add the v7 contract generation with delegation records - Task 7 of PLAN_003_v7_beta_ecosystem_addons
- feat(shared): compute addon-provided abilities at runtime, never persisted - Task 6 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): ship an addon.json descriptor for every in-pack addon - Task 5 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill): add the addon registry to .dwp/config.json with one shared reader - Task 4 of PLAN_003_v7_beta_ecosystem_addons
- test(skill): guard the standalone methodology across addon configurations - Task 3 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): integrate the vim editor addon as a pinned thin integrator - Task 2 of PLAN_003_v7_beta_ecosystem_addons
- fix(skill): refresh dogfood pins and make the suite portable - Task 1 of PLAN_003_v7_beta_ecosystem_addons
- fix(shared): keep benchmark self-test version fixtures distinct (#58)


## [7.0.0-beta.1] — 2026-10-09 (pre-release)

### Changes

- feat(skill)!: DeepWorkPlan v7 — addon registry, descriptors, abilities, v7 delegation records and ecosystem integrators (#59) [skip release]
- fix(shared): never label a pre-release pack as a release in benchmark records - Task 16 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): pin the ecosystem products to their released tags and smoke them - Task 15 of PLAN_003_v7_beta_ecosystem_addons
- fix(skill): harden the v7 surface and add the public-hygiene check - Task 14 of PLAN_003_v7_beta_ecosystem_addons
- docs(skill): document the v7 surface and set the DWP standard to 7.0.0 - Task 13 of PLAN_003_v7_beta_ecosystem_addons
- ci(release): add a manual pre-release channel that never moves the stable line - Task 12 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons)!: rewrite the devcontainer addon as a vendor-neutral devcontainer-kit integrator - Task 11 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons)!: rewrite the herdr addon as a thin integrator of herdr-peers - Task 10 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): add the agentkit addon as the headless delegation transport - Task 9 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill): wire delegation into create, execute, status and verify - Task 8 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill)!: add the v7 contract generation with delegation records - Task 7 of PLAN_003_v7_beta_ecosystem_addons
- feat(shared): compute addon-provided abilities at runtime, never persisted - Task 6 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): ship an addon.json descriptor for every in-pack addon - Task 5 of PLAN_003_v7_beta_ecosystem_addons
- feat(skill): add the addon registry to .dwp/config.json with one shared reader - Task 4 of PLAN_003_v7_beta_ecosystem_addons
- test(skill): guard the standalone methodology across addon configurations - Task 3 of PLAN_003_v7_beta_ecosystem_addons
- feat(addons): integrate the vim editor addon as a pinned thin integrator - Task 2 of PLAN_003_v7_beta_ecosystem_addons
- fix(skill): refresh dogfood pins and make the suite portable - Task 1 of PLAN_003_v7_beta_ecosystem_addons
- fix(shared): keep benchmark self-test version fixtures distinct (#58)


## [6.1.0] — 2026-10-06

### Changes

- feat(skill): add opt-in benchmark field metrics and plan learnings (#56)
- fix(shared): refresh an intact generated view instead of reporting a human edit (#55)


## [6.0.2] — 2026-10-01

### Changes

- docs(addon): point the dailybot addon at agent-skill v3.23.2 (#53)


## [6.0.1] — 2026-09-28

### Changes

- fix(docs): align current v6 guidance and provenance (#52)


## [6.0.0] — 2026-09-28

### Changes

- feat(skill)!: ship v6 guarded lifecycle and numbered plans (#51)


## [5.5.4] — 2026-09-25

### Changes

- ci: do not cancel an in-flight grok review when another label lands


## [5.5.3] — 2026-09-25

### Changes

- ci: grok self-review workflow + vendored ai-diff-reviewer v3.1.1 refresh


## [5.5.2] — 2026-09-25

### Changes

- docs(addon): bring the AI Diff Reviewer addon documents to v3 (v3.1.1)


## [5.5.1] — 2026-09-17

### Changes

- Merge pull request #47 from DailybotHQ/docs/ai-diff-reviewer-v2.3.1
- docs(addon): pin AI Diff Reviewer to v2.3.1


## [5.5.0] — 2026-09-17

### Changes

- Merge pull request #46 from DailybotHQ/feat/autonomous-working-principles
- feat(onboard): teach autonomous working principles in repository guidance


## [5.4.0] — 2026-09-17

### Changes

- Merge pull request #45 from DailybotHQ/feat/ai-diff-reviewer-v2.3.0-addon
- feat(spec): resolve the tmp/ vs plan-output contradiction
- test(addon): derive the reviewer pin assertion from the vendored version
- docs(addon): pin AI Diff Reviewer v2.3.0 and record the incomplete-review gate


## [5.3.0] — 2026-09-13

### Changes

- Merge pull request #44 from DailybotHQ/feat/v5-reliability-closure
- fix(execute): a plan that cannot publish is blocked, not quietly completed
- test(skill): verify packaging, compatibility and evidence portability
- ci: make the workflow actually execute the reliability guarantees
- feat(skill): demonstrate the v5 lifecycle with fresh-context acceptance runs
- docs(skill): align the shipped methodology and public skill claims
- feat(skill): measure realistic instruction paths and reduce avoidable load
- feat(skill): make flow activation explicit and portable
- feat(resume): harden interruption recovery and workspace persistence
- feat(reliability): complete task 4 - preserve truth when scope or acceptance criteria change
- feat(reliability): complete task 3 - make plan completion a verified, recoverable operation
- fix(reliability): complete task 2 - guard state transitions and retain per-command evidence
- fix(reliability): complete task 1 - define operational guarantees and verified testing registry


## [5.2.0] — 2026-09-13

### Changes

- Merge pull request #43 from DailybotHQ/feat/v5-phase3
- chore(dogfood): sync the vendored deepworkplan mirror to feat/v5-phase3 — Task 11 of PLAN_v5_superiority_guarantee
- feat(skill): tier the remaining read paths so no flow exceeds its v5.1.0 bundle — Task 11 of PLAN_v5_superiority_guarantee
- feat(spec): publish the v5 schema line and align the standard to 5.0.0 — Task 10 of PLAN_v5_superiority_guarantee
- docs(skill): close the Lite parallelization-declaration drift — Task 9 of PLAN_v5_superiority_guarantee
- feat(onboard): verify every skills-CLI install — tag pin, non-empty, retry-once, byte-exact fallback
- feat(resume): tier the read path — assessment-first, execute contract at its Step 5 moment
- feat(execute): tier the read path — essential-now, trigger-conditional, never-by-default
- feat(skill): enforce the AGENTS.md lean-index budget and the feature-tier docs architecture — Task 5 of PLAN_v5_superiority_guarantee
- feat(execute): add the Final Review documentation reconciliation sweep — Task 4 of PLAN_v5_superiority_guarantee
- feat(skill): add the boy-scout documentation discipline to the task contract


## [5.1.0] — 2026-09-12

### Changes

- Merge pull request #42 from DailybotHQ/feat/v5-phase2
- chore(dogfood): sync the vendored deepworkplan mirror to feat/v5-phase2
- feat(skill): keep plan state JSON, ship the targeted update-state helper
- docs(evaluation): record the released v5.0.0 tree measurement
- fix(create): Lite anatomy and Step 4.5 checklist require per-task Context
- feat(onboard): ship dwp-verify and dwp-upgrade delegators, seven-command kit
- fix(tests): derive the pack-version pin from the router frontmatter


## [5.0.0] — 2026-09-12

### Changes

- Merge pull request #41 from DailybotHQ/fix/methodology-final-hardening
- feat(skill): harden author sub-skill, plan-local analysis_results contract, setup.sh parity
- chore(skill): refresh the dogfood copy to the hardened pack
- docs(evaluation): add the final-hardening evaluation record
- feat(upgrade): add the deepworkplan-upgrade sub-skill (/dwp-upgrade)
- feat(skill)!: align the DWP standard with the product line (2.4.0 -> 4.0.0)
- feat(verify): enforce the Context section the v4 spec already mandates
- feat(guide): absorb corpus-proven long-plan machinery — optional Stage Gates and enriched Plan Variables
- feat(create): every plan declares its execution-parallelism decision explicitly
- fix(addon): one cross-addon consent matrix — no contradicting surface left
- fix(addon): devcontainer entrypoint link_persist seeds volumes correctly — now regression-tested
- fix(addon): close the stale addons/README.md mirror rows left by the design-system and reviewer policy tasks
- feat(addon): dependency upgrade becomes near-default — offered for every repo with declared dependencies
- feat(addon): design-system smart install - mandatory offer, acceptance-gated install
- fix(addon): reviewer augmentation reviews the plan's explicit diff, not the tracking ref
- fix(addon): finish the ai-diff-reviewer mirror audit across SKILL, SPEC and INTEGRATION
- feat(skill): one-purpose-per-task decomposition rule across the methodology
- fix(skill): one approval rule and promotion recovery across the lifecycle
- fix(skill): pin mode-aware hub readiness and block insufficient legacy fallbacks
- fix(skill): hub returns to its saved root and keeps child DWP_DIR isolated
- fix(skill): orchestrator hand-off templates can no longer false-pass
- fix(verify): stop false conformance without Python and accept bold-label fields


## [4.0.3] — 2026-09-11

### Changes

- Merge pull request #40 from DailybotHQ/fix/provenance-standard-version
- fix(onboard): stamp the standard the checker enforces, and resync the dogfood


## [4.0.2] — 2026-09-11

### Changes

- Merge pull request #39 from DailybotHQ/fix/v4-lifecycle-contracts
- docs(readme): document the verify sub-skill and the methodology it rests on
- chore(dogfood): resync the vendored copy to 4.0.1 after merging main
- Merge remote-tracking branch 'origin/main' into fix/v4-lifecycle-contracts
- fix(addon): repin the documented AI Diff Reviewer install to v2.0.1 and gate it


## [4.0.1] — 2026-09-11

### Changes

- Merge pull request #38 from DailybotHQ/fix/v4-lifecycle-contracts
- fix(verify): one plan contract for both eras, with the legacy path restored
- fix(state): preserve v2 task evidence and validated commits


## [4.0.0] — 2026-09-11

### Changes

- Merge pull request #37 from DailybotHQ/feat/lite-plan-lifecycle
- fix(create): author each task contract once, and name the promotion recovery
- feat(skill)!: remove the refined draft and .dwp/drafts entirely
- fix(verify): repair Lite conformance defects and settle the approval axis
- fix(create): make the Lite-first flow actually executable
- fix(test): commit Lite fixtures and make lite-plans.bats CI-safe
- fix(verify): validate Lite state correspondence
- feat(lifecycle): ship Lite-first plan workflow
- test(verify): cover Lite plan contracts
- feat(execute): support Lite plan lifecycle
- feat(create): add Lite-first creation and option grammar
- feat(spec): define Lite and Full plan lifecycle


## [3.0.0] — 2026-09-10

### Changes

- Merge pull request #36 from DailybotHQ/feat/token-efficiency-upgrade
- chore(ci): remove AI reviewer workflow
- fix(review): harden resume and legacy conformance gates
- fix(review): preserve local review across legacy plans
- fix(review): remove remaining execute-time install guidance
- fix(review): unify onboarding-only reviewer installation
- fix(review): reconcile final review protocol and references
- fix(review): Dailybot opt-in wording, completed-plan SECURITY_REVIEW gate, portable checksums
- fix(review): align progressive-load triggers and refresh dogfood for required local review
- fix(fixtures): avoid dead link in partial materialization README
- feat(create): resumable plan materialization — manifest first, README skeleton, recorded analysis, status flipped last
- feat(skill)!: release Deep Work Plan v3 on standard 2.3.0
- feat(addons): make the AI Diff Reviewer local review a required baseline component; CI surface stays opt-in
- fix(review): PR #36 review corrections — skills decision before validation, conformance DWP_DIR resolution, identity checks, re-measured ledger
- feat: v2.17.1 — progressive disclosure, targeted upgrade path, Final Review consolidation
- feat(adoption): targeted upgrade path, troubleshooting decision path, pilot evidence
- docs(skill): compatibility matrix and bidirectional cross-agent handoff evidence - Task 20 of PLAN_dwp_token_efficiency_upgrade
- docs(skill): publish the efficiency evaluation with an honest evidence ledger - Task 19 of PLAN_dwp_token_efficiency_upgrade
- fix(create): repair ten defects found by the behavioral evaluation - Task 18 of PLAN_dwp_token_efficiency_upgrade
- test(skill): state-layer schema/contract regressions and CI wiring - Task 17 of PLAN_dwp_token_efficiency_upgrade
- feat(skill): conformance accepts both lifecycle shapes, checks identity and reports harness-version findings - Task 16 of PLAN_dwp_token_efficiency_upgrade
- feat(onboard): testing sections for mobile, infrastructure and generic presets plus the contributor testing matrix - Task 15 of PLAN_dwp_token_efficiency_upgrade
- feat(onboard): add the verified testing section to the eight backend presets - Task 14 of PLAN_dwp_token_efficiency_upgrade
- feat(onboard): add the verified testing section to the nine web presets - Task 13 of PLAN_dwp_token_efficiency_upgrade
- feat(onboard): verified testing discovery, testing-map generation and targeted harness upgrade - Task 12 of PLAN_dwp_token_efficiency_upgrade
- feat(resume): bounded-context resume with boundary-aware recovery, takeover and state-first status - Task 11 of PLAN_dwp_token_efficiency_upgrade
- feat(execute): affected-scope gates, bounded repair, task-local closure and Final Review completion - Task 10 of PLAN_dwp_token_efficiency_upgrade
- feat(refine): lifecycle-aware plan edits with evidence invalidation and explicit migration - Task 9 of PLAN_dwp_token_efficiency_upgrade
- feat(create): materialize directly in trust mode and generate efficient-by-construction plans - Task 8 of PLAN_dwp_token_efficiency_upgrade
- docs(guide): align the split guide with spec 2.3.0 - Task 7 of PLAN_dwp_token_efficiency_upgrade
- refactor(guide): split the methodology guide into flow-scoped files behind a routing index - Task 7 of PLAN_dwp_token_efficiency_upgrade
- feat(spec): make testing-guide content normative and define install/onboard/upgrade adoption - Task 6 of PLAN_dwp_token_efficiency_upgrade
- feat(spec): recoverable state, closed-schema versioning and standard discovery - Task 5 of PLAN_dwp_token_efficiency_upgrade
- feat(spec): one Final Review, task-local skills decisions, optional report, mode-aware create - Task 4 of PLAN_dwp_token_efficiency_upgrade
- feat(spec): select validation gates from the touched surface and state the unit-first posture - Task 3 of PLAN_dwp_token_efficiency_upgrade
- test(efficiency): add pre-registered fixtures, oracles and instruction-load measurement - Task 2 of PLAN_dwp_token_efficiency_upgrade
- docs(adr): ratify the token-efficiency architecture and quality contract - Task 1 of PLAN_dwp_token_efficiency_upgrade


## [2.17.1] — 2026-09-08

### Changes

- Merge pull request #35 from DailybotHQ/fix/security-audits-e006-w012-trust
- chore(skill): refresh dogfood copy with the round-2 review fixes
- fix(skill): align resume trust wording with the DWP Resume Protocol (spec 5.3)
- chore(skill): refresh dogfood copy with the review-fix round
- docs(security): self-audit grep #5 catches un-tagged skills installs; precise history
- fix(skill): concrete pass-through wrappers, full design-system scope, read-only status tools
- fix(skill): pin every remaining cross-repo install in onboard, spec, and reviewer docs
- chore(skill): refresh dogfood copy with the audit-invariant changes
- docs(security): codify skills.sh audit invariants in review rules and repo docs
- fix(skill): add trust boundaries to every write-capable SKILL.md
- fix(addon): pin ai-diff-reviewer install example and document supply-chain trust
- fix(addon): pin Dailybot skill installs to tags, drop unpinned clone path
- fix(addon): gate SSH seeding behind explicit opt-in, make AI-CLI wrappers pass-through
- Merge pull request #34 from DailybotHQ/chore/stop-self-dogfood-deepworkplan
- ci(release): stop auto-overwriting repo-adapted deepworkplan dogfood [skip release]


## [2.17.0] — 2026-07-16

### Changes

- Merge pull request #33 from DailybotHQ/feat/ai-diff-reviewer-addon
- fix(ci): ignore vendored IAR docs links; address AI review warnings
- feat(review): upgrade AI Diff Reviewer to v2 with skip-ai-review
- docs(addon): align Flow A consent copy with required extension bootstrap
- docs(spec): align ADDONS.md never-block wording with SR gate discipline
- fix(addon): scope never-block to local-review invocation only
- chore(review): require methodology-integrity checklist in AI review
- fix(addon): require extension bootstrap before Flow A onboarding completes
- fix(security): remove lexical install-pipe strings from addon docs
- fix(review): split local SR never-block from Flow B secrets
- fix(review): address AI Diff Reviewer warnings on PR #33
- fix(ci): unbreak frontmatter, bats catalog, and markdown-link-check after vendoring
- docs: describe pr-review workflow, vendored-skill dogfooding, and CURSOR_API_KEY setup
- chore(review): add Cursor-based pr-review workflow gated on ready label
- chore(review): add repo-tailored .review/extension.md for skill repo
- chore(review): install dailybot v3.10.3 and ai-diff-reviewer v1.7.0 vendored
- feat(dwp): augment Security Review with ai-diff-reviewer local pass when addon installed
- feat(dwp): add ai-diff-reviewer addon (opt-in, two-flow, defers to upstream v1.7.0)


## [2.16.3] — 2026-07-15

### Changes

- Merge pull request #32 from DailybotHQ/security/eliminate-remote-installer-pipes
- fix(security): eliminate remote-installer pipes flagged by Snyk E005 / Socket W012


## [2.16.2] — 2026-07-15

### Changes

- Merge pull request #31 from DailybotHQ/ci/auto-dogfood-after-release
- fix(docs): drop link to skills-lock.json until first release creates it
- ci(release): auto-dogfood vendored skill after each release
- fix(setup): ignore OS-generated .DS_Store inside skills/ and .agents/
- Merge pull request #30 from DailybotHQ/chore/refresh-dogfood-2.16.1
- chore(skill): refresh dogfood copy to v2.16.1 [skip release]


## [2.16.1] — 2026-07-14

### Changes

- Merge pull request #29 from DailybotHQ/docs/dailybot-addon-3.10.3
- docs(addon): align Dailybot addon with agent-skill 3.10.3 and CLI >= 3.7.0


## [2.16.0] — 2026-07-11

### Changes

- Merge pull request #28 from DailybotHQ/feat/cursor-agents-symlink
- chore(skill): sync dogfood copy with .cursor symlink changes [skip release]
- feat: add .cursor → .agents directory symlink alongside .claude → .agents
- Merge pull request #27 from DailybotHQ/chore/dogfood-skill-copy
- chore(skill): replace dogfood symlink with full skill copy [skip release]


## [2.15.1] — 2026-07-11

### Changes

- Merge pull request #25 from DailybotHQ/docs/dailybot-addon-align-3.4.0
- ci: ignore no-color.org in markdown link check
- docs(addon): align Dailybot addon with agent-skill 3.4.0 and CLI >= 3.1.2


## [2.15.0] — 2026-06-12

### Changes

- Merge pull request #24 from DailybotHQ/feat/design-system-interface-profiles
- feat(addon): generalize design-system gate to interface surfaces (visual-ui, cli-output, conversational profiles)


## [2.14.1] — 2026-06-12

### Changes

- Merge pull request #23 from DailybotHQ/fix/dogfood-docs-security-md
- docs(security): add docs/SECURITY.md so the repo dogfoods its own conformance floor


## [2.14.0] — 2026-06-12

### Changes

- Merge pull request #22 from DailybotHQ/feat/mandatory-security-review-final-task
- test(skill): update conformance fixtures to the three-final-task protocol
- feat(skill): per-task security discipline — shift security left of the tests task
- feat(skill): add mandatory Security Review final task and harden the SECURITY.md requirement


## [2.13.0] — 2026-06-10

### Changes

- Merge pull request #21 from DailybotHQ/feat/dailybot-addon-hook-enforcement
- feat(addon): offer deterministic hook enforcement in the dailybot addon


## [2.12.0] — 2026-06-10

### Changes

- Merge pull request #20 from DailybotHQ/feat/dailybot-event-model
- feat(addon): dailybot plan lifecycle event model — kickoff, blocked, and state-derived payloads


## [2.11.0] — 2026-06-09

### Changes

- Merge pull request #19 from DailybotHQ/feat/next-level-spec
- feat(verify): automated conformance checker (conformance.sh) with bats coverage
- feat(skill): spec 2.2.0 — plan state layer, rigor tiers, resume protocol, agent-workspace archetype


## [2.10.1] — 2026-06-09

### Changes

- Merge pull request #18 from DailybotHQ/test/agents-dogfood-coverage
- test(skill): lock in the .agents/ dogfood structure with a bats suite


## [2.10.0] — 2026-06-09

### Changes

- Merge pull request #17 from DailybotHQ/chore/spec-version-2.1.0-sync
- feat(onboard): verify gate, evidence-based scale decision, idempotent plan-driven
- docs(spec): unify methodology spec version to 2.1.0 across all docs


## [2.9.0] — 2026-06-09

### Changes

- Merge pull request #16 from DailybotHQ/docs/spec-version-2.1.0
- Merge branch 'main' into docs/spec-version-2.1.0
- feat(onboard): add plan-driven onboarding for large repos (Phase 2b)
- chore(skill): dogfood DWP by adding the .agents/ kit + .claude symlink


## [2.8.1] — 2026-06-09

### Changes

- Merge pull request #15 from DailybotHQ/docs/spec-version-2.1.0
- docs(spec): bump DWP_SPECIFICATION and DOCUMENTATION_STANDARD to 2.1.0


## [2.8.0] — 2026-06-09

### Changes

- Merge pull request #14 from DailybotHQ/feat/test-validation-discipline
- feat(spec): make test & validation discipline a first-class part of the loop


## [2.7.0] — 2026-06-07

### Changes

- Merge pull request #13 from DailybotHQ/feat/design-system-docs-location
- feat(addon): place design-system DESIGN.md under docs/, discovered via AGENTS.md index


## [2.6.0] — 2026-06-07

### Changes

- Merge pull request #12 from DailybotHQ/feat/design-system-addon
- feat(addon): add design-system addon (repo-root DESIGN.md), default-on when detected


## [2.5.0] — 2026-06-06

### Changes

- Merge pull request #11 from DailybotHQ/feat/product-spec-doc-standard
- docs(onboard): make the "readable by anyone" rationale explicit for PRODUCT_SPEC
- feat(spec): require PRODUCT_SPEC.md in the docs/ standard (MUST, all archetypes)


## [2.4.0] — 2026-06-05

### Changes

- Merge pull request #10 from DailybotHQ/feat/preset-catalog-and-agent-hosts
- feat(onboard): expand preset catalog to 22 stacks + add OpenCode/Antigravity hosts


## [2.3.0] — 2026-06-05

### Changes

- Merge pull request #9 from DailybotHQ/feat/provenance-integrity
- docs(skill): report security via GitHub private vulnerability reporting; drop email + SLA
- docs(skill): ship a TRUST.md trust statement + self-audit inside the skill
- feat(setup): publish + verify SHA256SUMS provenance for releases


## [2.2.2] — 2026-06-03

### Changes

- Merge pull request #8 from DailybotHQ/docs/context-first-narrative-and-logo
- docs(skill): context-first narrative + brand logo in README


## [2.2.1] — 2026-06-01

### Changes

- Merge pull request #7 from DailybotHQ/docs/silent-routing-when-ai-first
- docs(skill): make already-AI-first routing silent


## [2.2.0] — 2026-06-01

### Changes

- Merge pull request #6 from DailybotHQ/feat/router-start-here
- docs(execute): document autonomous mode + context-window checkpointing
- feat(verify): add the verify sub-skill (objective conformance check)
- feat(skill): add 'Start here (first run)' section to the router


## [2.1.0] — 2026-06-01

### Changes

- Merge pull request #5 from DailybotHQ/ci/harden-release-push-order
- ci(release): push main before tagging; bump checkout to v5
- Merge pull request #4 from DailybotHQ/ci/fix-auto-release-quoted-commits
- ci(release): pass commit log + version via env to harden auto-release
- Merge pull request #3 from DailybotHQ/docs/readme-powered-by-dailybot
- Merge branch 'main' into docs/readme-powered-by-dailybot
- feat(onboard): enumerate dependency-upgrade addon in Phase 7b
- fix(addon): use ASCII hyphens in dependency-upgrade name (was U+2011, failed validate-frontmatter)
- feat(addon): add opt-in dependency-upgrade addon (package-manager agnostic)
- feat(author): add deepworkplan-author sub-skill (skills/agents/commands generator)
- Merge pull request #2 from DailybotHQ/docs/readme-powered-by-dailybot
- docs(skill): use the official Dailybot "Powered by" section in the README
- Merge pull request #1 from DailybotHQ/docs/powered-by-dailybot
- docs(skill): add "Powered by Dailybot" footer to the README


## [2.0.2] — 2026-05-30

### Changes

- fix(docs): point install commands and repo URLs at the real DailybotHQ org


## [2.0.1] — 2026-05-30

### Changes

- fix(docs): repoint broken cross-reference links in guide and addons spec


## [2.0.0] — 2026-05-21

### Changes

- Initial public release of the DeepWorkPlan methodology as an installable,
  Markdown-first agent skill pack distributed via skills.sh and OpenClaw.
- **Methodology v2** — the canonical standard for an AI-first "autopilot" repo
  (`AGENTS.md` + `docs/` + per-module docs + `.agents/` + `.claude → .agents`
  symlink) and the Deep Work Plan workflow, with **two archetypes** handled
  explicitly: orchestrator hub vs individual repo.
- **Single-step `create`** — the plan flow gathers context, drafts, and refines
  into one final plan in a single pass (the legacy two-step draft flow is gone).
- **`.dwp/` output convention** — all plan artifacts live in a gitignored
  `.dwp/` directory (`.dwp/plans/`, `.dwp/drafts/`), replacing the legacy
  `.agent_commands/agent_deep_work_plans/results/` path.
- **Reasoning-based onboarding** (`deepworkplan-onboard`) — reasons about a
  target repo's stack and archetype and generates *adapted* docs/config rather
  than blind-copying a template.
- **Six sub-skills** — `create`, `execute`, `refine`, `resume`, `status`, and
  `onboard`, plus a router meta-skill.
- **Extensible addons** — an opt-in addons mechanism whose first addon adds a
  reproducible, compose-based devcontainer to an onboarded repo.
- **Repo-dev infrastructure** — conventional-commit auto-release, multi-agent
  `setup.sh` installer, SKILL.md frontmatter validation, and CI, all enforcing
  the ship boundary (only `skills/deepworkplan/` installs).

> This release supersedes the prior unpublished `repo-ready` /
> `deepworkplan` v1 framework work; v2 is the first distributable methodology.
