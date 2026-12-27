# Lesson: a mutation test only proves a rule if the test reaches a state where the rule alone decides (#2084)
Topics: testing workers

A per-hash error count ("an edit resets it") looked tested by "park, edit, retry". But parking deleted the count file, so the reset was never needed there: breaking the hash check left every test green. The fix was a case where only the rule matters: two errors, edit, one error -> must not park.

How to apply: after each mutation that survives, ask which other code path already produces the expected result, and write a case that avoids that path.
