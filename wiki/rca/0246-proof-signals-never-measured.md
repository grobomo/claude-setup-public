# RCA: RCA proof signals were never measured, so a prevention fix could me...
<!-- Index: RCA: RCA proof signals were never measured, so a prevention fix could me... || #4882 -->

## Symptom
RCA proof signals were never measured, so a prevention fix could merge and do nothing unseen

## Timeline
- 2027-01-01: RCA 0206 merged (PR 4843, reviewer for self-change PRs) with signal "self-change PRs waiting at needs-main-review over 2 h: 0".
- 2027-01-02 10:05 CST: the signal failed (PR 4255 waited 8 h+) 30 min after the fix merged; nothing had measured it (dl-833f127e, dl-71bdb6c6).

## Cause chain (5 whys)
1. Why did a failed fix go unseen? No job ran the signal.
2. Why? tools/rca_system.py only checked that a Proof signal line exists and has a number (#4782).
3. Why was that enough? The rule asked for "a system", and the lint could only read text.
4. Why not a command? The signal is prose ("per week: 0"), with no agreed way to measure it.
5. Why not noticed? check-fix-worked (#4859) measures cards, not RCA pages.

## Why tests missed it
The lint test used a good page with a number and called it proved.

## Why nobody noticed sooner (missing alarm?)
No alarm: a signal is only read by a person who thinks to look.

## Fix
Each page from 0193 on has a `Check:` line in its "System that prevents it" section: an allowed command (exit 0 = the signal holds) or `manual WHY`. tools/check-rca-proof (clock job check-rca-proof, every 6 h) runs the Check of each page 1 h after the page landed and raises ONE alert per failing RCA (again only after a pass in between). tools/check-rca-system refuses a page without it. Checks were backfilled for 0193 on: the enforcing test where one exists and runs under 55 s, tools/check-self-change-wait for 0206, else manual. Test: tests/test_rca_proof.sh.

## Prevention
Done: the lint, the job, the backfill. Open: turn each `manual` Check into a command (they are listed by `grep -l "^Check: manual" wiki/rca/*.md`).

## System that prevents it
Enforced by: tools/check-rca-proof
Proof signal: RCA pages from 0193 on with no Check line: 0 on main
Check: tools/check-rca-system
