# Lesson: run the code to check what it emits; a raise call in a docstring is not a raise (#2312)
Topics: testing

The coverage test (#1976) greps for `--kind K --source S` on a pain-raise line, so a sensor whose docstring says "Raise call: pain-raise --kind X" counts as covered. Running every paired sensor with a failing fixture and a stub pain-raise (tests/pain/test_sensor_emits_catalog_kind.py) showed only 3 of 15 sensors with a producer (ci-failing, tool-crash, state-mismatch) emit anything; the other 12 only print or document the call. They are in KNOWN_MISMATCH so a follow-up card can wire them.

Pattern: when a test checks a behaviour by reading the source text, add one that runs it with a stub at the boundary (here PAIN_CMD) and reads what the stub saw.
