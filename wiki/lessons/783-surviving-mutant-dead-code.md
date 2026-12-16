# Lesson: a mutant that survives can mean dead code, not a missing test (#783)

In tools/usage-pace a CSV row was skipped when the weekly field was empty (`or not p[2]`), as lesson 271 asks. Deleting that check on purpose (tools/run-mutation) left every test green, including the one with an empty field. The reason: the next line, `float(p[2])` inside `try/except ValueError`, already skips the row. The check was dead code, so the fix was to delete it, not to add a test. Before writing a test for a surviving mutant, ask whether the mutated line can change any result at all.

Check: `tools/run-mutation FILE OLD NEW -- TEST`; if it survives, read the lines just after OLD for a second guard.
