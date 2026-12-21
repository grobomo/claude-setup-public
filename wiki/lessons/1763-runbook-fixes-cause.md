# Lesson: map an incident to an auto-fix only if the fix removes the cause, not just the symptom (#1763)
Topics: testing

When mapping 32 RCA pages to runbooks, a title-level guess gave six kinds a restart or retry. Reading each page's cause chain showed those causes were code bugs (a wrong mark, a long lock, an argv limit, an empty field): a restart would clear the alarm and the bug would fire again. Rule: give each row a "fixes the cause? y/n" column and send every "n" straight to diagnosis. Also, keep the expected owners in the test by hand, not read from the table under test, or a wrong edit passes.
