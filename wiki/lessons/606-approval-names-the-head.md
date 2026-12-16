# Lesson: an approval must name the commit it approves, and come from a place only the approver can write (#606)

The merge sweep refused every PR whose auto-review said `needs-main-review`, and nothing read the manager's later "Manager: OK" comment. So the manager merged those PRs by hand, which skipped the sweep's board verify (PR 385).

First fix (rejected in review): gate 4 read a "Manager: OK (head abc1234)" PR comment. But workers and the manager post as the same GitHub login, and anyone can type the `[L4 claude]` tag. Any worker could approve its own PR with one comment. Text on a shared account proves nothing about who wrote it.

Fix: the manager runs `tools/approve-pr N`. It writes `pr-N-HEAD12.ok` (mode 0600, first line `manager-ok #N HEAD40`) into the auto-reviews folder, the same trust model as the saved review. Gate 4 accepts it only if it is a regular file (opened with no symlink following), owned by the uid that runs the sweep, not group- or world-writable, and names this PR and the full head. The PR comment it also posts is a trail for humans; nothing reads it back.

Points to reuse:
- Put the trust boundary where identities really differ. Here that is the Linux user, not the GitHub login.
- Name the full head in the approval: a push after it must not ride on it (same idea as lesson 578-guard-checks-the-head).
- Write secret-ish files with `os.open(..., O_CREAT|O_EXCL|O_NOFOLLOW, 0o600)` plus `fchmod`, then `os.replace`: the umask cannot widen it and a planted symlink is not followed.
- Test the hole itself: a forged "Manager: OK" comment with no file must not merge. Ownership needs root to fake with chown, so the test fakes `os.getuid` instead.

Source: PR 385 comments in this repo: "[L4 claude] Manager: OK (head d91168b)", then "[L4 router] Merge sweep: not merged at commit d91168b: self-review: needs-main-review", then merged by hand on 2026-12-15 (`gh pr view 385 --comments`, command output). Head check idea: [578-guard-checks-the-head.md](578-guard-checks-the-head.md). Gate code: `tools/self-merge-pr` (gate 4), `tools/approve-pr` and [self-merge-worker-prs.md](../howto/self-merge-worker-prs.md).

Check: `bash tests/test_self_merge_pr.sh` ends with `fail=0` (cases tagged #606 and approve-pr).
