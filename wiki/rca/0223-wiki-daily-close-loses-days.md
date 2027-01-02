# RCA: wiki-daily closed on a conflict lost two days of pages (#4947)
<!-- Index: RCA: wiki-daily close loses days || #4947, part of #3967 -->
Topics: clock

## Symptom
PR 4011 (pages for the 2026-12-30 merges) and PR 4242 (2026-12-31) were closed unmerged by the owner loop ("conflict the rebase cannot fix"). The last merged wiki-daily PR was 3788 (2026-12-29), so two days of wiki updates were lost.

## Cause chain (5 whys)
1. Why were the days lost: the PR was closed and nothing else would produce those pages.
2. Why did the rebase conflict: the same module README and howto pages are edited every day, and PRs merged to main touch them between the run (22:30) and the merge, so a generated page edit collides with a hand edit.
3. Why close: tend-wiki-daily-prs (#4329) treated a failed rebase like any PR; but the pages are generated, so a rebase is the wrong repair (regenerating is).
4. Why is a close final: update-wiki-daily looked only at the PRs merged today (Chicago date). Yesterday's merges were never looked at again.
5. Why nothing caught it: the tests covered "close on a stopped rebase" as the wanted behaviour, and no test had a day with no wiki-daily PR followed by another.

## Fix
- update-wiki-daily covers every PR merged since the last merged wiki-daily PR was opened (7 day search window), so a missed day is caught up and 2026-12-30 and 2026-12-31 are in the next run.
- update-wiki-daily --regen BRANCH redoes the run on a fresh branch from current main and force-updates the branch (the PR stays open, its body is refreshed); if no page is left to change it closes the PR.
- tend-wiki-daily-prs calls --regen when the rebase fails instead of closing.
- While any wiki-daily-* PR is open, no second one is made (two overlapping PRs would conflict).
- Tests: tests/test_clock_job_update-wiki-daily.sh (missed day, open PR, regen, regen with no change) and tests/test_clock_job_tend-wiki-daily-prs.sh. Mutations: dropping the since filter, and replacing the regen call with a close, each fail a test.

## Prevention
A bot PR whose content is generated is repaired by generating it again, never by closing it; and a daily job reads "since the last success", not "today".

## System that prevents it
Enforced by: tests/test_clock_job_update-wiki-daily.sh and tests/test_clock_job_tend-wiki-daily-prs.sh (fixtures: missed day, open PR, conflict regenerates, regen with no change closes)
Proof signal: the next wiki-daily PR names every merge since the previous merged one; closed-unmerged wiki-daily PRs per week: 0
Check: bash tests/test_clock_job_update-wiki-daily.sh
