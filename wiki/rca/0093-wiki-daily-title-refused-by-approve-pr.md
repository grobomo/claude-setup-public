# RCA: the wiki-daily PR title was refused by approve-pr (#4317)
<!-- Index: RCA: wiki-daily PR title refused by approve-pr || #4317, part of #1728 -->
Topics: clock

## Symptom
2 bot PRs (3586 and 3788) needed a hand retitle before approve-pr took them; PR 3586 also sat 4 h and the watchdog flagged it.

## Cause chain (5 whys)
1. approve-pr refused the PR. Why: its title had no card number.
2. Why: the job titled it "wiki-daily: wiki pages for PRs merged DAY"; approve-pr wants "#N ..." or "(part of #N)" (card_of in tools/card_blocked.py).
3. Why: the job was written (#3967) as a bot, not as a worker PR; nobody read the approve-pr rule for it.
4. Why no test: the test fake `gh` dropped the title, so nothing checked it.
5. Why nothing else caught it: the two rules lived in two files with no shared check.

## Fix
- Title ends "(part of #N)", N from `UPDATE_WIKI_DAILY_CARD` (default 3967).
- Test: the fake gh keeps the title and the test runs card_of on it; the old title fails it.
