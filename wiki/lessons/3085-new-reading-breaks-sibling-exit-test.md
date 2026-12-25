# Lesson: a new reading in a shared tool breaks every sibling test that asserts exit 0, so give each one the new input (#3085)
Topics: testing

Adding worker-pr-stale to tools/write-pain-readings made tests/pain/test_pain_readings_oom.py fail: it ran the tool with only the memory input and asserted exit 0, and the new reading's missing PAIN_PRS_FILE turned that into exit 1.

Rule: when a tool runs several independent parts and exits 1 if any fails, run all its tests (here tests/pain/test_pain_readings_*.py), not only the new one, and give each test a harmless value for the new input (an empty `[]` PRs file).
