# Lesson: a test that fakes the start command cannot catch a refusal inside it (#4288)
Topics: testing routing
<!-- Index: Lesson 4288: fake start hides refusal || keep one test that runs the real route-start -->

The pin-fix test replaced route-start with a stub, so route-start's own refusal (manager label, rc 2) never ran and fix runs failed live while the test passed.

- Keep at least one test that runs the real start in its prompt-only mode with a fake gh.
- A refused start (rc 2) is not a failed run: give the counted round back.
