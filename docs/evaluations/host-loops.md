# Host loops: a plan run to done by a real agent

What was checked: that a real agent CLI, driven only by the loop prompt and
the pack's next-action step, runs a Deep Work Plan to `done` and stops on the
plan's own verdict (`skills/deepworkplan/guide/loops.md`). Not measured:
provider tokens or cost, success rates over many runs, interactive host
loops (see "Not verified").

## Setup

A throwaway git repository with the pack copied into the host's skill
folder, and a two-task v8 plan materialized through `ledger.py` from
`tests/fixtures/v7/contract-minimal-v7.json`: task 1 creates `src/a.txt`
(gate `test -f src/a.txt`), task 2 creates `src/b.txt` (gate
`test -f src/b.txt`). The driver:

```bash
bash shared/loop.sh --plan .dwp/plans/PLAN_001_loop_smoke --max 6 -- <agent command>
```

## Runs (2026-12-06)

| Agent | Command | Result |
|---|---|---|
| Claude Code 2.1.337 | `claude -p --allowedTools "Bash Read …"` (prompt appended last) | exit 4 after 3 runs: the option took the prompt as a tool name, the agent exited 1 each run, and the idle budget stopped the loop. This led to the `{prompt}` placeholder. |
| Claude Code 2.1.337 | `claude -p {prompt} --allowedTools "Bash,Read,Write,Edit,Glob,Grep,Skill"` | exit 0 in 34 s. One run did both tasks through the ledger (journal: approval, task_start, gate_run, observation, view_render per task), saw `loop: stop (done)` and stopped; the driver's next probe read `done`. |

| Codex CLI 0.172.0 | `codex exec -s workspace-write {prompt}` (the prompt with the Completion rule below) | exit 0 in 2 min 25 s. One run did both tasks (journal events 2–9), then the Completion section: `VERIFICATION_RECEIPT.json`, the evidence export and `SECURITY_REVIEW.md` (no critical; the local AI Diff Reviewer reported unavailable), and stopped. The sandbox refused writes to the git index, so its files stayed uncommitted. |

In the Claude run the agent skipped the plan's Completion section (receipt,
export, Final Review), because the prompt then said to stop at
`loop: stop`. The prompt and `guide/loops.md` now say that `done` means:
run the Completion section once if it has not run, then stop. The Codex run
used that prompt and ran the section.

Both runs used a prompt that named the step without spelling `--nudge`;
each agent still ran it with `--nudge` (the router's continue rule), and
both left `analysis_results/loop-nudges.json`. The prompt now spells
`next_action.py --nudge`, so the stall count does not depend on the
router being read.

Both runs reported the fixture's third criterion (`AC-prose-only-criterion`,
bound to no task) as unsatisfied; Codex recorded that closing it needs a
contract amendment. That comes from the fixture, not the loop.

## More runs (2026-12-06, PLAN_016)

Same fixture, one throwaway repository per agent, the pack under
`.agents/skills/deepworkplan` with `.claude`, `.cursor` and `.gemini`
linked to `.agents`:

| Agent | Command | Result |
|---|---|---|
| cursor-agent 2026.11.13 | `cursor-agent -p --force --trust` | exit 0 in 62 s: both tasks, then the receipt, the export and `SECURITY_REVIEW.md`. |
| agentkit 1.6.0 | `ak run claude --pick --auto --` | exit 0 in 87 s: both tasks and the Completion section (the local AI Diff Reviewer reported not installed). |
| Antigravity 1.5.9 | `agy --dangerously-skip-permissions -p {prompt}` | exit 0 in 132 s: both tasks, each committed, and the Completion section. |
| Gemini CLI 0.66.0 | `gemini -p {prompt} --approval-mode yolo` | exit 4 in 12 s: the workspace was not trusted, so the CLI exited 55 three times; the driver stopped and recorded a C7 blocker. |
| Gemini CLI 0.66.0 | the same with `--skip-trust` | exit 4 in 11 s: the account could not sign in ("This client is no longer supported for Gemini Code Assist for individuals"); the driver stopped the same way. |

In both Gemini runs the driver did what it is for: a CLI that cannot act
never makes the loop spin, and the plan records why it stopped.

## Not verified

- Claude Code's interactive `/loop` and Codex's interactive `/goal`: both
  need a live session. The guide's instructions for them rely on the same
  next-action step and stop verdict that the headless runs exercised.
- A full Gemini CLI run: the account used could not sign in.
