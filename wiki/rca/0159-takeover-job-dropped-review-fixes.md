# RCA: fix-cap takeover jobs dropped open review fixes (#4654)
<!-- Index: RCA: takeover job dropped review fixes || fixed in #4654, part of #1728 -->

Found: 2026-12-31, planner draft dl-023e5035. Part of #1728. Source: the card text of #4654 (not a live replay).

## Symptom
- Three takeover jobs for PR 4045 (dl-a3e5e1d5, dl-9b9d29c4, dl-56aab227) each named only the body stat.
- The 04:49 CST auto-review of head 3c3f448 listed three fixes: CI red at d578ecf not explained, the stat, and a JSON-schema test missing from Tests.
- The 12:40 re-review still said changes; the P0 PR stayed open about 9 h more and one worker run was wasted.

## 5 whys
1. Why was the job incomplete? The manager wrote it by hand and copied the machine-check line "grade 9/10: stat FAIL".
2. Why by hand? No tool built a takeover job from the review; the review file was the only full list.
3. Why did the machine line look complete? It sits at the top of the review and names a FAIL; the model-found fixes are below it under "Fixes:", so a quick read stops at the first failure.
4. Why did nothing catch it? tools/delegate checked only the RCA and quote rules; nothing compared a job's text with the review it acted on.
5. Why did the system allow it? Takeover jobs were treated like any free-text job, though they have a machine-readable source of truth.

## Fix (#4654)
- tools/takeover-job-text N builds the job from the newest auto-review of PR N: every "Fixes:" item and "Earlier findings still open" line verbatim, with head and review time. Repo paths become "the NAME file" so the planner's split files no "After: PR N" wait (dl-14e1af4a).
- tools/delegate refuses a job that says "past its fix cap" or "p0-support:fix-cap-takeover" unless it names "PR N" and contains every open item of that review.
- Tests: tests/test_takeover_job_text.sh, tests/test_delegate_takeover_refusal.sh.

## Proof signal
For each takeover card, the next auto-review shows no "Still open from an earlier review" item the job left out.
