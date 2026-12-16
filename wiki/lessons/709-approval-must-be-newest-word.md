# Lesson: an approval gate must check that nothing newer took it back (#709)

`guard-protected-merge.py` allowed a hand merge when any review on the HEAD commit started with "Manager: OK". It never looked at later comments. On PR 489 (#703) the manager posted the OK at 04:14, a send-back comment (`<!-- manager: changes -->`) came at 04:18 on the same head, and a hand merge at 04:22 was allowed. The worker's fix could then not be pushed.

The gap: "an approval exists" is not "the newest word is an approval". A gate tied to the commit catches new pushes (a new head needs a new OK), but a send-back adds no commit, so it is invisible to a commit-only check.

Fix: take the newest OK on head (`submitted_at`), then deny if any PR comment with the send-back marker has a later `created_at`. A new OK after the send-back clears it. The comments read fails closed, like the rest of the guard.

- Approve/reject signals that live in different places (reviews vs comments) must be compared on one timeline.
- Test both orders (OK then send-back, send-back then OK) and a second OK; a mutant that drops the time compare must fail a test.

Check: `bash modules/claude/continuous-work/tests/test_guard_protected_merge.sh` prints `ok   2 <- gh pr merge 7` and `fail=0`.
