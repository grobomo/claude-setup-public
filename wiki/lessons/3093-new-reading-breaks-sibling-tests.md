# Lesson: a new reading in write-pain-readings makes every sibling reading test fail until each test gives it inputs (#3093)
Topics: testing pain

The tool runs all readings in one process and exits 1 if any one has
bad input. Tests that assert exit 0 (the oom test) broke when the
data-wiped reading was added, because they passed no
PAIN_BASELINE_FILE. Fix: add the new inputs to those tests (as #3085
did with PAIN_PRS_FILE). Check: run all tests/pain/test_pain_readings_*
files after adding a reading, not only the new one.
