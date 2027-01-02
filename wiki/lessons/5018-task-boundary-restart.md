# Lesson: a restart trigger must sit before the items branch and need a seen-then-closed transition (#5018)
Topics: deploy-and-services testing

A "task line is empty" check alone fires on every fresh session (the start has no task yet) and a trigger placed after the secretary branch starves while items wait. Record the real task seen per session id and fire on the transition, before the items branch; add an asked-mark with a 10 min gap so a restart cannot loop.

Check: modules/claude/continuous-work/tests/test_work_hooks.sh modules/claude/continuous-work/tests/test_task_boundary.sh.
