# Lesson: a folded 5-minute timer becomes a 15-minute clock job; keep its flock and say so (#2587)
Topics: workers testing

The clock user jobs run once per cleanups run (15 min), so the finest cadence is 15 min. brief-manager-pr was a 5-minute timer under `flock -n`; folding it (part of #1728) slows it 3x. That is fine for a dry-run inbox reader, but the PR must state it. The job keeps the same lock file, so a run still going makes the next one exit at once; the test holds the lock and checks the agent does not run. The job derives the repo root from its own path instead of the old fixed ~/claude-setup, which also lets the test run it in a stub tree.

Check: `bash tests/test_clock_job_brief_manager_pr.sh`.
