# Lesson: a patch left in a PR body is not applied; give it a card (#909)

PR 299 merged the code and decision 0066 (one gated job, one tap per batch), but its workflow patch lived only in the PR body, because worker tokens cannot push `.github/workflows`. The test printed a calm `skip:` line, and nobody owned the follow-up. A day later fleet run 49933240175 asked for a tap per deploy job, the exact cost the decision was meant to remove. Pattern: when a merge leaves a step for someone else, open a card for that step at merge time; a skip line in a test is not a reminder.

Also: re-check a stored patch against main before applying it. deploy-fleet.yml had moved to the quay.io AlmaLinux image since PR 299, so the new job was aligned to it.

Check: sh modules/vps-builder/tests/test_apply_pending_approvals.sh prints `passed=59 failed=0` and no `skip:` line.
