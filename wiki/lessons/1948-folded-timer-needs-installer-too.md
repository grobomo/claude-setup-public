# Lesson: a fold is done only when the installer stops enabling the old timer (#1948)
Topics: deploy-and-services shell-and-scripts

Marking a timer "fold" in the inventory changes the count, not the system. The old installer would re-enable the old timer at the next deploy and the job would run twice. Move the job into the host runner, change the installer to disable and remove the old unit, and update the tests that checked the old unit.

**Lesson:** in `read` with IFS=tab, empty fields collapse (tab is whitespace). Use a placeholder such as "-" for an empty middle column.
