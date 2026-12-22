# Lesson: a worker's "Fixed" comment can arrive before its push; compare the PR head before a re-review (#2040)
Topics: workers board-and-github
<!-- Index: Lesson: "Fixed" comment before the push lands (#2040) -->

On 2026-12-22 at 01:12 CST claude5 commented "Fixed: (1) git rm of ... (2) note() now prints ..." on PR 1795. The PR head was still `ad1c03be`, the head the manager had sent back, and `git ls-remote` showed the same. The worker's `git push` (git-remote-http) was still running on its host.

Check: on a re-review item, first `git ls-remote origin refs/pull/N/head` and compare it with the head you sent back. Same head: the fix is not there yet, so review nothing and look again later.
