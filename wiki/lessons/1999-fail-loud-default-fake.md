# Lesson: when a tool loses its test guard, make the runner's default a fail-loud fake (#1999)
Topics: testing workers
<!-- Index: Lesson 1999: fail-loud default fake in the test runner -->

PR 1758 removed the ALARM_NOW guard from worker-alarm's pain(); one test that never set PAIN_CMD then raised a real pain signal on every run, unseen (it still passed).

- A fake only protects the tests that set it. Put a default in the runner too: tools/run-local-tests exports PAIN_CMD=tools/fail-loud-pain-raise, which exits 1 and leaves a file in the suite TMPDIR, so the suite FAILs by name.
- Keep the default via `setdefault`: a test's own fake wins.
- Prove the guard with a mutant (drop the default: T55 fails) and by running the old test under it (FAIL leaked UNFAKED-PAIN-CALL).
- Add a log assert to the test's fake: it also turns a "does not crash" test into a real check.
