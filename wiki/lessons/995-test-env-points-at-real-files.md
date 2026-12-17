# Lesson: a tool that now writes a second file needs that file faked in old tests too (#995)

file-standing-card gained a write to wiki/plans/backlog.md. The old tests
only faked the standing list and state, so one run marked the real
backlog as filed. Run the old tests once right after adding a new
input or output path, and check `git status` for stray edits; point the
new path at a missing file in the shared test env.

Check: `git status --short` after running a changed tool's tests shows only intended files.
