# Lesson: count Does/Check/Undo per step, not per file (#1203)

A file-wide count of "Undo:" lines passed when one step lost its undo, because the uninstall section had extra ones. Mutating one step showed it. Check each step's own block.
