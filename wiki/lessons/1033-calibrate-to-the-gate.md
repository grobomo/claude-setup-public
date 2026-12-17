# Lesson: change the copy, not the reference (#1033)

PR 787 made CI and the local check use the same font by forcing a new font on both. CI is the reference: every layout check (pixel limits like "first card under 300 px") was tuned to CI's own font. Forcing a new one moved CI layout and broke checks that were fine.

**Lesson:** to make two environments agree, change the one that is not the gate. Changing the gate re-opens every check calibrated to it.
