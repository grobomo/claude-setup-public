# Lesson: a mutation must undo the cause of the bug, not just the line that looks like it, or it can be an equivalent mutant (#3324)
Topics: testing shell-and-scripts

Card #3324 asked for a mutation "take the reason from the joined output again". Swapping only the reason line (`$_se` -> `$out`) survived: the new `out` puts stderr after stdout, so its last line is the stderr line anyway, and the mutant behaves the same as the fix. The real old bug was `2>&1` interleaving, so the mutant that matters is `2>"$_ef"` -> `2>&1`; that one fails test NC1.

How to apply: before writing a mutant, ask which line made the old behaviour wrong, and revert that. A mutant that survives may be equivalent, not a missing test: check before adding tests.
