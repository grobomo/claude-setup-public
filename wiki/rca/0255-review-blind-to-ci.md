# RCA: the auto-reviewer never saw CI results, so a CI send-back could not clear (#5216)
<!-- Index: RCA: auto-review blind to CI || fixed in #5216, part of #1728 -->

## Symptom
PR 3941 (#4379) at head 74be06a had leaks/scan, lint, tests and wiki green. The 23:50Z auto-review still kept "E1 open: no leaks/scan result". Both fix runs were spent and the fix cap alert fired.

## 5 whys
1. E1 stayed open: the rubric keeps an earlier finding open unless the diff, body or card shows it done.
2. Nothing the model saw showed CI: the data held card, plan, send-back, body, grade lines, diff.
3. ci_results() read CI, but only for guarded PRs, and only to make its own fix line.
4. It also counted every run, not the newest per name (an old red run on the same head).
5. No test fed a CI finding plus green checks.

## Fix
ci_lines() puts the newest run per check (ci_state.newest_runs, #1781) into the data for every review; the rubric says a CI finding clears on a green line. Test: tests/test_review_worker_pr_ci_wait.sh.

## System that prevents it
Enforced by: tests/test_review_worker_pr_ci_wait.sh
Proof signal: CI findings kept open with green CI: 0
That test: a red older run plus a green newer one shows green to the model (mutation: dropping newest_runs fails it).
Check: bash tests/test_review_worker_pr_ci_wait.sh
