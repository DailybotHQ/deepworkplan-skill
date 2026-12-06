# Loop turn: instruction bytes per continue prompt

What a looping agent reads when its loop, its lead or a daemon tells it to
continue a plan already in flight. Static measurement with
`tests/efficiency/measure-instruction-load.sh` (filesystem bytes of pack
instruction files; `/4` is a labeled estimate, never a token count). Not
measured: provider tokens, the plan's own files, tool output, re-reads after
a compaction.

## Before (pack at `ac8994b`, PLAN_014 T-5 start)

A continue prompt (herdr-peers' continue and usage-limit prompts) named the
resume flow:

| Read | Bytes |
|---|---:|
| resume entry bundle (router + `resume/SKILL.md`) | 32,170 |
| resume path for a v6–v8 plan (`resume-v6`, with its triggered companions) | 109,193 |

## After (this change)

The router's activation rule sends a continue prompt to the next-action step
(`shared/next_action.py --plan <dir> --nudge`, `spec/PLAN_STATE.md` §10):

| Read | Bytes |
|---|---:|
| `loop-turn`: the router, which carries the rule | 12,303 |
| next-action text output, a live 12-task plan (tool output, bounded) | 250 |
| next-action JSON output, same plan | 495 |

So a warm continue turn reads about 12.3 KB of instructions plus a
few hundred bytes of output, against 32.2 KB (entry) to 109.2 KB (v6 path)
before. That is a 62–89% cut in instruction bytes. The router itself shrank
by 11 B, because a redundant section was folded into the routing rules. The
resume entry bundle is 32,159 B, inside its 32,200 B bound.

## Limits

- An agent that has not run the execute flow in its session still reads
  `execute/SKILL.md` before its first write (the rule says so); a cold turn
  is therefore not the 12.3 KB figure.
- Bytes are instruction surface, not provider tokens; no billing claim is
  made.
- `tests/loop-turn-budget.bats` bounds the figure (≤ 12,800 B, under half
  the resume entry) and the output (≤ 600 B on a fixture plan).
