# Lesson: normalize text before you compare it (#420)

My first "same question twice" check compared ask markers as lowercase text. `alpha|beta` and `Alpha | beta` are the same question but differ in spaces around the `|`, so the check let the repeat through. My own test caught it (R1). Fix: split on `|`, trim and lowercase each option, then compare.

Also: a rule that refuses repeats breaks old tests that reused one marker (`yes|no`) on many issues. Give each test its own marker text.

Check: `bash tests/test_secretary_say.sh` (R1, R4).
