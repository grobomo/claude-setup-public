# Lesson: when the browser only runs in CI, run the mutants in CI too, and pick mutants the text checks cannot see (#3431)
Topics: testing

A browser test with a static text part hides a weak browser part: a mutant that edits a string the text checks look for is caught by them, so the browser part proves nothing. For the chat jump button (#3415), the mutants in `modules/comms-app/tests/jump-button-mutants.tsv` change code the text checks never quote (the badge `hidden` flag, the poll's `st` choice). take-screenshots.sh runs them with `tools/run-mutation --file` and `SHOTS_ONLY`/`SHOTS_CMD`, so only the jump test runs against the fake-data app; the step is red unless every mutant is CAUGHT.

Check: the step log lists CAUGHT for each row, with the browser FAIL line that caught it.
