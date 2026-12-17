# Lesson: a tool that runs in the live tree must record its progress in the state dir, never in a tracked file (#1003)

The backlog filer wrote "- filed: #N" into tracked wiki/plans/backlog.md. In the live tree that leaves a dirty file and can break pulls. State belongs in the state file next to the standing-job keys.

Check: after `--apply`, `cmp` the tracked input against a copy (test B3).
