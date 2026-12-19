# Lesson: gh pr diff fails with HTTP 406 over 300 files; fetch refs/pull/N/head and diff locally (#1491)
Topics: board-and-github shell-and-scripts

GitHub refuses a pull-request diff with more than 300 files: `gh pr diff` exits 1 with `HTTP 406 ... the diff exceeded the maximum number of files (300)` (`PullRequest.diff too_large`). Seen on PR 1160 (392 files): the auto-review failed with rc 2 on every router pass.

Fix pattern: on that error, `git fetch --no-write-fetch-head URL +refs/heads/BASE:refs/X/base +refs/pull/N/head:refs/X/head`, then `git diff refs/X/base...refs/X/head`. No checkout, so the live work tree is untouched; private refs avoid FETCH_HEAD races between runs.

Test it with a fake `gh` on PATH that prints the 406 text, a throwaway upstream repo with a `refs/pull/7/head` ref, and `GIT_DIR` pointing at a throwaway clone (tests/test_grade_worker_pr_large_diff.sh).
