# Lesson: gate a cut-over skip once per job, and read a missing switch tool as old (#3298)
Topics: shell-and-scripts deploy-and-services

The weekly runner skips the major-digest job under replies new in one place (run_job), so a later extra step cannot post twice. A missing or failing switch tool reads as old: the old writer keeps posting, never a silent gap. Same rule as #1878.
