# Lesson: compare a plan's step file lists with main by tool, not by eye (#1921)
Topics: workers testing

Splitting a phase plan into cards means knowing which step files already exist. Doing that by hand across seven plans is slow. `tools/plan-missing-files` reads the backticked paths on numbered step lines and prints those absent at a ref (default origin/main). Only paths with an inner "/" are checked: bare names such as `bell.json` are relative to a directory named elsewhere, and guessing that gave false hits. Sentences that say deleted or retired are skipped. Part of #1728.

Check: `tools/plan-missing-files --json` before cutting a phase into cards; `bash tests/test_plan_missing_files.sh`.
