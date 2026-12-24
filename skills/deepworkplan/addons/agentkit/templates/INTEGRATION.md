# Template — one headless delegate through `ak` (reason, don't copy-paste)

Reasoning guidance for running ONE delegate of a v7 or v8 plan through
coding-agents-kit. Fill every `<placeholder>` from the plan and the
machine; never guess. Preconditions are in `../../../execute/delegation.md`
(grant, `parallel_safe` or read-only, `addon:agentkit` in the effective
`subagents` sources). If any fails, do not delegate.

## 1. Prepare the worktree (writing delegate)

```bash
git worktree add ../<repo>-<delegation_id> -b dwp/<plan>/<delegation_id>
```

A read-only delegate gets no worktree: `--cwd` is the repository and the
prompt says "do not modify files"; record `"worktree": null`, and always
launch it with `--ask` (read-only intent means ask: autonomy in the
repository itself would approve writes to the developer's checkout).

## 2. Compose the prompt (data the delegate reads)

- The task objective and its `AC-*` criteria, verbatim.
- "Work only inside `<worktree>`; commit nothing outside it."
- What to return: a short summary of what changed and why.
- Never a secret value, never a broader scope than the task.

`prompt_digest` = `sha256:` + the SHA-256 of exactly that prompt text.

## 3. Record, then launch

```bash
python3 <pack>/shared/ledger.py --plan <dir> delegate launch --task <T-id> \
  --json '{"delegation_id": "<id>", "transport": "headless", "via": "agentkit",
           "kind": "<kind>", "profile": "<@profile, @default when the plan names none>", "target": "<worktree>",
           "worktree": "<worktree>", "prompt_digest": "sha256:<hex>"}'
mkdir -p <dir>/analysis_results/delegations/<id>
ak run <kind> @<profile> --cwd <worktree> --timeout <seconds> --output-format json [--ask] \
  -- "<prompt>" > <dir>/analysis_results/delegations/<id>/result.json &
```

A **read-only** delegate always gets `--ask`, with `--cwd` the repository
and `"worktree": null` (and `"target"` the repository) in the launch
record — read-only intent means ask:

```bash
ak run <kind> @<profile> --cwd <repo> --timeout <seconds> --output-format json --ask \
  -- "<prompt>" > <dir>/analysis_results/delegations/<id>/result.json &
```

A writing delegate launches in the kit's autonomy by default, inside its
worktree. Add `--ask` when the plan records the developer's opt-out; an
inherited `AGENTKIT_PERMISSIONS=ask` already wins without it, so never
unset it.
Never add `--auto` or spell a CLI autonomy flag; `--ask` is the only flag
the pack passes.

## 4. Observe

`ledger.py … delegate observe` and the background job's state. Check at the
pace the work changes; a timeout is already bounded by `--timeout`.

## 5. Collect and verify here

1. Read `result.json` — one object; `exit` 0 → `completed`, else `failed`
   (3 = CLI missing / not logged in; 4 = timeout; 5 = cancelled).
2. `ledger.py … delegate collect --task <T-id> --json '{"delegation_id":
   "<id>", "state": "<completed|failed>", "result_path":
   "analysis_results/delegations/<id>/result.json"}'`.
3. Review the worktree diff like any contribution; merge what is right. To
   have the same agent correct something, do it now, while the worktree exists
   and the task is open: record a new `delegate launch` (new `delegation_id`,
   same `"worktree"`), run `ak run <kind> @<profile> --resume <session_id> --cwd
   <worktree> --timeout <seconds> --output-format json [--ask] -- "<what is
   wrong>"` with the `session_id` of `result.json`, and collect it like the
   first. Create no worktree for it.
4. Run the task's gates here through `ledger.py gate` — only that is
   `observed` evidence. Then `complete` as usual.
5. `git worktree remove ../<repo>-<delegation_id>` once merged or abandoned.

## 6. Cancel

Send SIGTERM to the `ak run` job (the kit kills the process tree, exit 5),
then `ledger.py … delegate cancel --task <T-id> --json '{"delegation_id":
"<id>"}'`.
