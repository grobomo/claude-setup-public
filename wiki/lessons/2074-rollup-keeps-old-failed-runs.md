# Lesson: a CI status rollup keeps an old failed run next to its rerun, so judge each check by its newest run (#2074)
Topics: board-and-github testing

PR 1809 had a "Manager: OK" review and green checks in `gh pr checks`, yet it sat unmerged for about 17 minutes. Its `statusCheckRollup` held two rows for the same check, `lint-live-check / lint`: an old FAILURE and the newer SUCCESS of the rerun.

The merge sweep keeps only the newest run per check name, so it saw green and called tools/hand-merge-pr. hand-merge-pr wrapped each row alone before judging it, so the old FAILURE still read red ("CI failed (lint)"). The sweep marked that head as tried and never retried it.

The rule itself was known (lesson [check-runs latest is per suite](1781-check-runs-latest-per-suite.md)); only one of the two tools followed it. Two tools with two rules for "is CI green" will disagree sooner or later. Give them one shared function.

Check: feed a rollup with an old FAILURE and a newer SUCCESS of the same check to every tool that judges CI; all must say green. A newer FAILURE after an older SUCCESS must still say red.
