# DeepWorkPlan Guide — Host Loops (Claude Code /loop, Codex /goal, headless)

> Part of the DeepWorkPlan methodology guide. The routing index is
> [`GUIDE.md`](GUIDE.md); read only the guide files your flow names.

## 18. Host Loops

A Deep Work Plan carries its own loop: the plan tool's next-action step
(`shared/next_action.py`, [`spec/PLAN_STATE.md`](../spec/PLAN_STATE.md) §10)
names the one thing to do next and says whether the loop goes on. Every host
loop below uses that one signal, so a plan finishes the same way under any
agent, and only the plan decides that it is finished.

```
next_action.py --plan <dir> --nudge
  start / gate / complete / accept_handoff  ->  loop: continue
  done / blocked / stalled / unknown        ->  loop: stop (<reason>)
```

`--json` gives the same verdict as `loop: {"continue": bool, "reason": ...}`.

### 18.1. The loop prompt

One prompt works in every host. Name the plan folder:

> Continue the Deep Work Plan `<plan-dir>` in this checkout: run the plan
> tool's next-action step (`next_action.py --nudge`) and do the action it
> prints, then run it again, until it prints `loop: stop`. On `loop: stop (done)`, finish with the
> execute flow's Completion section (receipt, export, Final Review) if it
> has not run yet. If only the developer can unblock it, record the blocker
> in the plan state. Then stop.

### 18.2. The rules of a looping agent

1. **One firing, as much as fits.** Each firing runs the next-action step,
   does that action through the execute flow's steps and its gates, and runs
   the step again. Keep going while it prints `loop: continue` and the
   session has room; the next firing picks up from the plan state.
2. **Stop on `loop: stop`.** `done`: run the execute flow's Completion
   section once (`execute/v6.md`: receipt, evidence export, Final Review,
   the queue entry) unless it already ran, report, and end the loop. For a
   v8 plan the step says which: `final review: owed` (JSON
   `final_review: "owed"`) means the Final Review has not left
   `analysis_results/SECURITY_REVIEW.md` with no unresolved critical
   finding, so the plan is not finished; run it, then run the step again
   until it reports `recorded`. Never report the plan complete while it is
   owed.
   `blocked`: the blocker is already recorded; say what it needs and end the
   loop. `stalled`: record a blocker (class, resolver, needs) with
   `ledger.py block`, then end the loop. `unknown`: end the loop and run the
   resume flow when someone asks.
3. **Authority does not grow with a loop.** A loop runs inside the plan's
   recorded authority: gates, approvals, sign-offs and consent still stop it
   (`spec/AGENT_PROTOCOL.md` §7.5). Never skip a gate to keep a loop alive.
4. **Every firing counts.** Run the step with `--nudge` (the prompt says
   so): it counts each continue prompt; firings
   that bring no plan progress (no task started or closed, no criterion
   satisfied, no blocker or handoff change) turn into `stalled` at the plan's
   `autonomy.stall_budget` (default 3), so a loop can never spin
   (`spec/LOOP_ENGINEERING.md` §3.4). A stall on `accept_handoff` means
   no other pane took the packet: record it for the lead
   (`"resolver": "lead"`, needs: another pane accepts the handoff).

5. **Handoffs without Herdr.** Under `shared/loop.sh` each run gets its own
   `$DWP_LOOP_SESSION`; use it as your pane (`--pane`, `from.pane`), so the
   next run — a fresh agent — accepts the packet this run wrote. Inside one
   `/loop` or `/goal` session there is no successor: do not write a handoff;
   the host's own context management carries the session.

### 18.3. Per host

| Host | Loop | Start | Ends when |
|---|---|---|---|
| Claude Code | `/loop` | `/loop <the loop prompt>` (no interval: self-paced) | the step prints `loop: stop` — end the self-paced loop (stop its pending wakeup); a fixed-interval `/loop 10m …` is a scheduled task: delete it |
| Codex CLI | `/goal` (the `goals` feature) | `/goal <the loop prompt>` | the goal is met only when the step prints `done`; on `blocked` or `stalled`, report the blocker as the reason the goal cannot go on |
| Any CLI with a headless mode (Claude Code, Codex, Cursor, Antigravity, Gemini, agentkit) | `shared/loop.sh` | `bash shared/loop.sh --plan <dir> -- <agent command>` | the driver reads the step itself and exits (below) |
| Several agents, panes or accounts | herdr-peers autopilot (`addons/herdr/`) | the plan queue and the start brief (`guide/swarm.md` §17.6) | the daemon reads `plan_status.py --json` |

**Claude Code `/loop`.** Prefer the self-paced form (no interval): after
each firing either stop the loop on `loop: stop`, or schedule the next
firing soon (a minute or a few) while work remains. A fixed interval
suits waiting on something outside the plan, not the plan itself. Esc
cancels a pending self-paced wakeup.

**Codex `/goal`.** The goal's own completion check is the agent's
judgment; anchor it to the plan by naming the step in the goal (the loop
prompt above). `/goal pause`, `/goal resume` and `/goal clear` stay the
developer's controls.

**`shared/loop.sh` (any headless agent).** The driver probes the step
before every run and puts the loop prompt where an argument is exactly
`{prompt}`, or last when there is none. Use `{prompt}` (or end the command
with `--`) when an option before it takes several values — Claude Code's
`--allowedTools`, for one, would read a trailing prompt as a tool name:

```bash
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- claude -p
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- claude -p {prompt} --allowedTools "Bash,Read,Edit,Write"
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- codex exec
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- gemini -p
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- cursor-agent -p
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- agy -p {prompt}
bash shared/loop.sh --plan .dwp/plans/PLAN_007_x -- ak run claude --pick --
```

Each CLI keeps its own approval model: a headless run that may not use
its tools stops making progress, and the driver stops it. Gemini CLI
needs a trusted workspace headless (`--skip-trust` or
`GEMINI_CLI_TRUST_WORKSPACE=true`); where its individual tier no longer
signs in, Antigravity (`agy -p`) is the Google route.

It stops on the step's verdict (exit 0 done, 3 blocked, 6 unknown). On
`done` with the Final Review owed it runs the agent once more with a Final
Review prompt and asks again; still owed, it exits 7 instead of reporting
the plan complete. It also stops after
`--max-idle` runs (default: the plan's `autonomy.stall_budget`, else 3)
with no plan progress (4; it records a
C7 blocker on the plan's next task, resolved by the lead when a handoff is
pending and by a human otherwise, so a daemon reading the plan stops too), or at `--max`
iterations (default 25; exit 5). An agent that exits non-zero (a usage
limit, a crash) counts as a run without progress. The driver adds no
permission flag: the command line you give, and the plan's contract, are
the agent's whole authority. `--dry-run` prints the prompt it would send.
