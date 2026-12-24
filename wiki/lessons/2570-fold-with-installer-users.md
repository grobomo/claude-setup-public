# Lesson: when a fold empties an installer, check who used it as a test fixture (#2570)
Topics: deploy-and-services testing

install-watch-gsu-runs.sh was also the example heredoc installer for the deploy-main re-render test and the unit-drift test. Making it install nothing broke those two, not its own test. Before a fold, grep the installer name in tests/ and modules/*/tests/, and move such tests to another real installer (here install-sudo-audit-github-record.sh).

Check: `bash tests/test_clock_job_claude_watch_gsu_runs.sh`.
