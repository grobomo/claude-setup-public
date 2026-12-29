# Plan: weekly file organizer (#3973)
<!-- Index: Plan: weekly file organizer || #3973 #1728 -->

Goal (user, 2026-12-28): keep project files in functional folders and archive stale ones, every week, as reviewed PRs only.

## Slice 1 (this PR): the safety check
- tools/check-move-references PLAN [REPO]: plan lines `OLD NEW`. Fails (exit 1) on any reference left to an OLD path, printing FILE:LINE: KIND: OLD; kinds are units, tests, configs, docs, code. A wiki path is also searched without the `wiki/` prefix (relative links).
- Refuses (exit 2) a plan that moves wiki/decisions, wiki/lessons or wiki/lessons.md.
- Leaves out (exit 1) a path pinned by a gsu-file line in wiki/queue/*.steps.
- Archive: NEW under archive/ needs a line in archive/INDEX.md naming OLD (what, why, last change). Never deletes.
- Decision: wiki/decisions/0271-move-reference-checker.md.

## Slice 2 (same PR, review fix): the Saturday clock job
- modules/clock/user-jobs.d/weekly-file-organizer (+ .json): Saturday only (Sunday and Wednesday hold the weekly reviews). Files one worker-ok card per project (the router starts one worker run per card) in wiki/inventory/projects.md, claude-setup first.
- The run writes a plan, runs the checker, and opens one PR per folder using git mv.
- Test: tests/test_clock_job_weekly-file-organizer.sh (runs only on Saturday, one run per project) plus its local-tests.d conf.
- After #3969 and #3970 merge: the user-jobs README bullet and tests/test_readmes_name_their_parts.sh.
