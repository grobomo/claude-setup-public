# RCA: cards kept the manager label after two host-caused fails (#4308)
<!-- Index: RCA: manager label after two fails || #4308, part of #1728 -->
Topics: board-and-github

## Symptom
Five P0 cards (#3761, #3762, #3775, #3777, #3778) sat about 40 h with the manager label while 3 workers idled. On 2026-12-28, 20 of 561 push jobs failed with `/bin/grep: Function not implemented` between 06:29 and 08:51 CST (figures from the planner request dl-d13b9da2, not re-counted here).

## Cause chain (5 whys)
1. Why the manager label? `check()` in tools/route-cards-to-workers unlabels a card at failure `MAX_FAILS` (2) of "ended without a PR".
2. Why no PR? The push job failed (ENOSYS from grep) after the run ended; PR 3359 let runs end before their push, so the failure landed after the worker could react. PR 3375 added `--wait` so runs now wait for the push.
3. Why counted against the card? The fail count does not tell a host fault from a card fault.
4. Why 40 h? Nothing ever gave the card back; only the manager could relabel, and the manager was busy.
5. Why did nothing catch it? No test or alert covers "manager-labelled card, idle workers"; the starve alert counts only worker-ok cards.

## Open question: the ENOSYS
Not checked: whether `Function not implemented` came from the run's scope or sandbox being torn down after the run ended (the push job outlived it). Not tested here: it needs the live units, which workers may not run. With `--wait` (PR 3375) the push now runs inside the run, which should end it; if it returns, look at the job's cgroup at failure time.

## Fix
One automatic second chance: 60 min after failure 2 of 2 (env `HANDBACK_S`), the router gives the card worker-ok back exactly once, with a card note (table `handbacks`, step `fail_handback`). A third failure unlabels again and stays. Test: tests/runner/test_fail_handback.py. A plan named dl-7709a7a3 for this was not on main, so it is built here.

Why this over a reset of the count: a once-only handback bounds the cost of a real card fault to one more run, while a host fault no longer needs the manager.
