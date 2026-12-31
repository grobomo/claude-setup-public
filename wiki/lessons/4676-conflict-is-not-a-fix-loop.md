# Lesson: a merge conflict is not a fix loop, so it must not share the fix cap (#4676)
Topics: workers

A cap that stops red-CI retries also froze conflicting PRs: main moves, the conflict comes back, and the only exit was a manager review. Give a conflict its own small cap keyed on the thing that changes (the main head), and send the last resort to the planner, not the manager.
Check: tests/test_merge_conflict_rebase_run.sh (same main head: no run; new head: one run; cap used: one planner entry, no secretary item).
