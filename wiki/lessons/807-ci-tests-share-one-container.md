# Lesson: CI tests in one job share one container (#807)

PR 587 (#807): test_remove_admin_claude_copies.sh passed 12 of 13 in a fresh debian:12 container but failed 5 of 13 in CI. In the claude-user job each `run:` line uses the same container, and test_copy_claude_files_to_user.sh runs just before it. That test leaves the accounts "boss" and "claude" and an enabled `w.timer` in /home/boss. The new test's `useradd boss` failed ("already exists"), so the leftover timer link made the script refuse "Admin unit still enabled" in tests 2, 5, 9, 11 and 13. The first guess (a dash-only exit) was wrong; the failed log named the cause in its first lines.

Check: does any earlier `run:` line in the same job create the accounts or files your test creates?

- Give each container test its own account names and paths (here rmboss, rmclaude, rmtwin), or check `id NAME` and stop if it exists.
- Reproduce CI order, not only a fresh container: seed the leftovers of the earlier steps, then run the test.
- "Throwaway container" means throwaway per job, not per test.
