# Lesson: a test's "fake" value can become real when another PR lands; pick fakes outside every planned format (#299)

PR #60 (#299) made `[L3 claudeN]` a real speaker tag. Meanwhile #295 landed on main with a test that used `[L3 claude4] answer...` as a spoofed user comment. Each PR was green alone. After the rebase, `collect` rightly skipped that comment as a worker's own post, so test W3 failed: the worker got the issue body instead of the answer.

The code was right (a worker's own post must never come back to it as a user answer). The fixture was wrong: its "spoof" was now a valid tag. Fix: keep the spoof but put it mid-text, and add a check (W3b) that a real worker tag at the start is skipped.

Check: when a test fails only after a rebase, run it on plain main too (`git worktree add /tmp/m origin/main`). If main passes, the two changes interact: read which side's assumption the other one broke before touching code.
