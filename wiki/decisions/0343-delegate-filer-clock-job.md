# 0343: The filer runs on a 5 min clock, bounded (#4864)
<!-- Index: 0343 Delegate filer on a 5 min clock || one board read, cap, budget, 24 h age limit, supersedes folding -->
Topics: planner

Status: accepted. Extends 0340 ("Not yet": the timer that runs the filer).

## Context
The filer merged with no caller. 553 delegates were open, the oldest 8196 min; a dry run read the board once per key and was cut at 120 s. A full live run would have made about 180 cards, many old, superseded or done. The planner lane that used to file them failed 7 of 7 runs.

## Options
- a) Run the filer as is on a timer: slow (a lookup per key), floods the board with stale cards.
- b) Bound each run: one board read, a cap of adds, a time budget, newest first, no old key, superseded keys folded.
- c) Leave old keys to the planner only, no timer.

## Choice
b). `tools/file-delegate-cards --clock` (budget 60 s, at most 5 adds, keys under 24 h) is started every 5 min by the fast clock lane (`modules/clock/user-jobs-fast.d/file-delegate-cards`, a 10 s launcher: transient unit plus `flock -n`, so runs never overlap). No new systemd unit file, so no retired-units.d entry.

## Why
- One `board cards-json` read gives all "dl-KEY:" titles; only a key about to be added gets its own lookup (the crash window between add and log stays covered).
- A small cap and a budget bound the damage of a bug and the load; newest first serves live work before backfill.
- Keys over 24 h are likely done or superseded: the ledger summary counts them ("N older than 24 h") for the planner to fold or file. The 60 min alarm (`delegate-ledger` exit 1) looks at fresh keys only, so it does not stay red for old ones.
- A later delegate saying "supersedes dl-X" folds X (state "folded by KEY").
- Sources: the practices named in 0340 (idempotency key, bounded retries, dead letters). Reddit: asked via broker; web and Stack Exchange were not searched again for this step (gap, said plainly).
- Reddit (community opinion, not official docs; r/sysadmin, answered via broker, thin evidence: 1 close thread, comment scores 1-2): a KnowBe4 PhishRIP runaway-query thread. Its RCA found no per-action cap (OP suggested about 1,000 items or 1 h of runtime), no kill switch, and blank input that failed open (matched everything); the fault was caught by a detector, not a limit; restores were capped at 200 per batch, so undo was slow. Nobody there discussed idempotency keys or age limits. What we keep from it: a hard cap and time budget per run (5 adds, 60 s), fail closed on a failed lookup (exit 1, nothing added), and the run line counts what was capped so a detector can see it. A kill switch is the existing clock job toggle (remove the job file). Age limit and idempotency rest on 0340, not on Reddit.
