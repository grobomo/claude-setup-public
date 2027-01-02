# RCA: self-change PRs had no automated reviewer (#4843)
<!-- Index: RCA: self-change PRs no reviewer || #4843, part of #1728 -->

Found: 2027-01-01, planner key dl-1096a59e (refiles dl-3924fc08). Part of #1728.

## Symptom
Six worker PRs sat at needs-main-review on 2027-01-01 08:35 CST (4199, 4255, 4263, 4282, 4245, 4268). PR 4199 (#4693) waited since 18:28 the day before and is the fix that unblocks PRs 4093 and 4153. The user ruled no hand review on 2026-12-30.

## 5 whys
1. Why did they wait? Decision 0302 point 2 keeps PRs that change the reviewer at needs-main-review, for the manager.
2. Why the manager? A reviewer must not approve its own change, and the only other reviewer was a person.
3. Why no second automated reviewer? 0302 solved "reviewer judges itself" by removing the judge, not by adding an independent one.
4. Why not caught when the user banned hand review? The ban was recorded as a rule for the manager; no check listed the paths that still ended in a hand review.
5. Why did the refiled key sit 6 h? It had no supply tag, so it stayed in the rest band (planner starved: 0 startable).

## Options (rule 7)
Community opinion: asked r/devops (#3032); the 3 threads fetched (jq null checks, alert thresholds, cloud cost) do not cover a bot approving its own change. Only loosely related: validate output before shipping, human approval before agent actions. No community evidence for or against this design; it rests on the official branch-protection model.
Docs: GitHub says PRs use CODEOWNERS from the base branch, so a PR cannot pick its own reviewer; an Actions bot approval should not be the only approval for CI changes (Palo Alto Cortex rule appsec-cicd-187); never run PR code where tokens are (securely-using-pull_request_target).
1. Keep the manager. Breaks the user's ruling.
2. Same reviewer approves itself. Breaks the two-person rule.
3. A second reviewer: separate code, prompt and rubric, deterministic gate scan first, CI read at head, fails closed, and it never approves its own files.

## Fix
Option 3: tools/review-self-change-pr, rubric wiki/howto/review-self-change-prs.md, decision 0342 supersedes 0302 point 2. Tests: tests/test_review_self_change_pr.sh.
## System that prevents it
Enforced by: tests/test_review_self_change_pr.sh
Proof signal: self-change PRs waiting at needs-main-review over 2 h: 0
Check: tools/check-self-change-wait
