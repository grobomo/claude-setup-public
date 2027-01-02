# Check that an idle-cause fix worked
<!-- Index: Check that an idle-cause fix worked || tools/check-idle-fix, #4778 -->

A card whose merged PR has a `## Plan` naming an idle cause (for example
`p0-standby/none-startable`, as printed by `tools/measure-worker-busy --causes`)
is checked by `tools/check-idle-fix`:

1. It runs for every card in Verify, once 4 h have passed since the merge.
2. It sums the cause's idle minutes over all workers for the 3 h before the
   merge and for the 3 h starting 1 h after it.
3. It posts both numbers on the card. If after > before / 2 (the cause did
   not fall by at least half) it moves the card back to Queued.
4. Each card is judged once (state file `check-idle-fix.json` in the state
   dir). An unreadable meter judges nothing and is retried next run. A cause
   that was 0 before the merge stays in Verify (nothing to fall).

Only a cause written as `p0-standby/...`, `merge-backlog/...` or
`no-cards/...` inside the Plan section counts; the same text under another
heading is ignored. Run by hand with `--dry-run` to print the verdicts only.
Wiring it to a timer is a manager step (see the PR of #4778).
