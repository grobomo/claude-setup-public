# Lesson: a sensor for a renamed message must match the old text too, or old journal lines read as healthy (#2285)
Topics: pain testing

RCA 0028 changed the stop-all journal text from the placeholder "remote: not saved" to "NOT SAVED (why)". The worker-unsaved sensor matches both, and a test per form proves it: a mutation that drops the old form fails the placeholder test. Rule: when a sensor watches log text that has changed, keep a test for every past wording still in old logs.
