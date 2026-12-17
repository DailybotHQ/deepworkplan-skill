# Installation and agent compatibility matrix

What is actually proven about installing this pack and running it on a given
agent — and, just as importantly, what is not.

## Evidence levels

Every cell below carries one of four levels. They are not interchangeable.

| Level | Means |
| --- | --- |
| **Documented** | A route or agent is described in our docs. No test asserts it. |
| **Install-tested** | An automated fixture or a recorded run proves the files land correctly. Proves installation only. |
| **Fixture-tested** | A scripted test drives the shipped helpers through a workflow (no agent involved) and asserts the records. Proves the machinery, not that an agent follows it. |
| **Behavior-tested** | An agent actually ran the create → execute → interrupt → resume workflow using the installed pack, and the result was inspected. |

A smoke install is never evidence of behavior. We do not publish a blanket
"works with any coding agent" guarantee, because we have not run every agent.

## Installation routes

| Route | Level | Evidence |
| --- | --- | --- |
| `npx skills add DailybotHQ/deepworkplan-skill` | **Install-tested** | Local run into an isolated project (see caveat below); release workflow also smoke-installs each published tag into a temp dir and asserts the version |
| `git clone` + `./setup.sh --host <agent>` | **Install-tested** | `tests/setup-sh.bats` exercises **every** advertised host route in an isolated `HOME` |
| `./setup.sh` (auto-detect) | **Install-tested** | `tests/setup-sh.bats`; the "no agents detected" branch skips on machines where an agent is on `PATH` |
| Manual per-agent copy/clone | **Documented** | `docs/INSTALLATION.md` method 4; same directory map `setup.sh` uses |
| OpenClaw native (`openclaw skills install`) | **Documented** | `docs/OPENCLAW.md`; no OpenClaw runtime available in our test environments |

### Caveat found while install-testing the skills CLI

Installing into a project that the CLI maps to many agent targets, **32 of those
targets failed** with `ENOENT … mkdir …/.agents/skills/deepworkplan` while the
CLI still exited `0` and printed `Done!`. The canonical
`.agents/skills/deepworkplan` directory *was* created and the per-agent
symlinks that matter (for example `.claude/skills/deepworkplan`) resolve to it,
so the install is usable — but the exit status of `npx skills add` is not a
reliable signal that every requested target succeeded. Check the printed
per-target lines, or verify the specific directory your agent reads.

This is upstream CLI behavior, not a property of this pack.

## `setup.sh` host routes

All nine advertised host routes are asserted in `tests/setup-sh.bats`: the pack
symlink plus all nine sub-skill symlinks
(`create`, `execute`, `refine`, `resume`, `status`, `onboard`, `verify`,
`author`, `upgrade`) must appear in the documented directory.

| `--host` | Skills directory | Level |
| --- | --- | --- |
| `claude` | `~/.claude/skills` | Install-tested |
| `cursor` | `~/.cursor/skills` | Install-tested |
| `codex` | `~/.codex/skills` | Install-tested |
| `windsurf` | `~/.codeium/windsurf/skills` | Install-tested |
| `copilot` | `~/.copilot/skills` | Install-tested |
| `cline` | `~/.cline/skills` | Install-tested |
| `gemini` | `~/.gemini/skills` | Install-tested |
| `opencode` | `~/.config/opencode/skills` | Install-tested |
| `antigravity` | `~/.antigravity/skills` | Install-tested |

Guarantees also covered by fixtures:

- **Idempotent** — a second run produces the same links without error.
- **Non-clobbering** — a real file already sitting at a skill path is left
  untouched, and the remaining routes still link.
- **No preexisting agent directory required** — `setup.sh` creates the tree.
- **No network required.**

## Runtime self-containment

Plan creation now requires **Python 3.9+** for numbered folder allocation;
plan selection by ID, slug, or `latest` uses the same standard-library helper.
The allocator uses POSIX file locking (`fcntl`) so concurrent creators cannot
claim the same ID; it requires a POSIX Python environment such as macOS,
Linux or WSL.
Plan verification also requires Python 3.9+, using only its standard library.
The shell entry point returns `2` with `UNVERIFIED` when Python is missing or
too old, so a CI gate cannot accept an unchecked plan. Structural failures
return `1`; fully checked structural success returns `0`. Repository-only
checks and the installer do not require Python. No dependency is auto-installed.

The installed directory must work without this repository's `tests/`,
`scripts/`, `docs/` or `.github/`, and without the website.

- A fixture asserts that **no runtime Markdown file under
  `skills/deepworkplan/` links to repo-only infrastructure**.
- Link resolution was checked against a freshly installed pack and against the
  candidate tree: **260 local links checked in the candidate, zero broken.**
  Eight unresolved targets exist and are all *illustrative* — sample task
  filenames inside a documented example plan (`1.task_add_discord_message_handler.md`)
  and `{N}` template placeholders in the orchestrator templates. They are
  prose, not navigation.
- Bash 3.2 compatibility is preserved (no `mapfile`, associative arrays, or
  `${var^^}` in shipped scripts); CI runs the installer on macOS and Linux.
- `shared/context.sh` emits JSON that survives **hostile-but-valid paths** —
  spaces, shell metacharacters, and embedded quotes or backslashes in the
  repository path or `DWP_DIR` are escaped, so the single-line output stays
  parseable (`tests/resume-integrity.bats` round-trips such paths through a
  JSON parser).

## Agent behavior

Installation says nothing about whether an agent can *run* the workflow. An
agent needs tool execution and repository permissions; no installer can supply
those.

| Agent | Level | Evidence |
| --- | --- | --- |
| Claude Code (Anthropic) | **Behavior-tested** (2.3.0-era workflow) | Behavioral evaluation scenarios; authored and resumed plans in the bidirectional handoff (both directions passed, one run per direction on a small fixture) |
| OpenAI Codex (`codex-cli` 0.153.4, reported model GPT-6) | **Behavior-tested** (2.3.0-era workflow) | Authored and resumed plans in the bidirectional handoff (both directions passed, one run per direction); also the truncated instrumented arms, which produce no efficiency claim |
| Cursor, Windsurf, Copilot, Cline, Gemini, OpenCode, Antigravity | **Install-tested only** | Directory routes asserted; no workflow run recorded |

The behavior evidence above predates the contract generations (v6–v8). No
agent run of the current default — a v8 plan created, executed, interrupted
and resumed — is recorded yet; the v8 workflow is **Fixture-tested** (the
bats suites named below). That gap is stated, not assumed away.

### Portable sequential path

The methodology's required path is plain file reads, edits and shell commands.
Slash commands, subprocess agents, parallel teams, persistent sessions, hooks
and proprietary task APIs are conveniences: when they are absent the sequential
path still works. What an agent cannot do without is executing tools and
reading/writing the repository.

Capability fallbacks are stated per capability in
[`../skills/deepworkplan/shared/troubleshooting.md`](../skills/deepworkplan/shared/troubleshooting.md) §5
(invoke by name without slash commands; sequential research without subprocess
agents; sequential execution of parallel groups without teams; the on-disk plan
folder is the cross-session state without persistent sessions). The parity
rule there is normative: the sequential method working on a host is **not**
native parallel parity and is never reported as such — a host supports a flow
when the flow's guarantees hold there, not when every convenience exists.

### Flow activation

`tests/activation-contract.bats` pins the **static activation contract**: the
intent-to-flow routing policy onboarding installs in the repository index
(explicit planning creates, execute/resume invoke those flows, status/verify
stay read-only, ordinary direct edits never silently become plans, trust is
not a flow selector, discovery is local), the exact post-onboarding next
command, the delegator templates' thinness and routing targets, and the
capability-fallback wording. These are contract-presence checks on files —
they are **not** evidence that any model reliably routes a fresh request into
the right flow. That routing reliability is behavioral evidence, recorded per
harness under the evidence levels above when live acceptance runs exist; none
is claimed from static strings.

## Lite and Full plans

The Lite/Full lifecycle is **structurally tested** by `tests/lite-plans.bats` and
the schema-contract checker: a ready Lite plan with inline task locators passes
conformance; interrupted materialization, unresolved promotion, duplicate or
missing anchors, gate-less tasks, false counts and unsafe locators all fail; and
legacy v1 plans retain their v1 schema path. This is **not** a claim that any
listed agent has behavior-tested Lite creation — planning-intent routing and
recommendation quality remain an explicit open gap, recorded in
[the lifecycle evaluation](evaluations/lite-plan-lifecycle.md). The portable contract is Markdown plus JSON and shell validation, so
agents that can read and write their workspace can follow it; behavior evidence
continues to be recorded per harness above.

## Cross-agent handoff

See [the handoff record](evaluations/cross-agent-handoff.md) for the
bidirectional (A→B and B→A) interrupted-plan experiment, its results, and its
limits.

## v6 evaluation strata (2026-09-26)

For the v6 evaluation campaigns only: the preregistered host/model strata are
the `claude` CLI and the `codex` CLI headless launches (see
`docs/evaluations/v6/TELEMETRY.md` for the adapters and their counter
sources). This section is **Documented** level — the probes and bounded
canaries discover actual counter exposure at execution time; it is not
behavior-tested evidence about the pack itself.

At runtime a v6 host additionally states its **abilities** through the
closed negotiation set of `shared/resources.py`
(`stop_agent`, `meter_spend`, `meter_tokens`, `meter_wall_clock`,
`cancel_children`, `model_routing`, `subagents`, `telemetry`); the
all-False floor is the documented minimal host and every ability it lacks
degrades the matching limits to advisory with the reason named — never to
a silent or invented enforcement. `spec/V6_RESOURCES.md` is the normative
contract; `bats tests/v6-budget.bats` is the fixture-tested evidence.

The v6 **plan generation** is a parallel lifecycle, not a host stratum: a
plan folder is v6 by its artifacts (`manifest.json` contract pointer,
`contract.json`, `contracts/` chain) and v5/v6 plans coexist in one
`.dwp/` — each keeps its own recorded lifecycle, and no flow migrates
across generations (`spec/V6_LIFECYCLE.md`), with one explicit
one-directional bridge: `shared/migrate_v6.py` (preview → guarded migrate
→ verified rollback) turns a v5 plan into a v6 plan on request, importing
its gate evidence as `imported` records with v5 provenance and blocking
any criterion whose v5 evidence cannot carry until the gates re-run under
v6; the v5 checker refuses a migrated folder naming the contract, so a v6
plan can never slide back under the v5 runner. With the current 8.x pack,
new plans use v8 by default (an explicit request still creates v6 or v7);
`bats tests/v6-lifecycle.bats` is the fixture-tested evidence for the
wiring, including the read-only status/verify surfaces and the guarded
materialization sequence.
