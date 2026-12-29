# Lesson: a refusal test must hit one check alone, or a mutation of that check goes unseen (#3903)
Topics: testing
The first AuditLog test (dir with a log and a shot) still passed when the log check was dropped, because the shots check refused the same dir with the same error. Each guard needs a case only it can catch (a dir with only a log).
Check: tools/run-mutation printed NOT CAUGHT, then CAUGHT after the log-only case was added.
