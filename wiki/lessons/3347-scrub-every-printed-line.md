# Lesson: scrub each output line with the repo scanner, not a new regex (#3347)
Topics: runner
<!-- Index: Lesson 3347 scrub printed lines || reuse scan_line via importlib -->

A tool that prints session text must not leak it. Load tools/scan-for-private-data.py with importlib and call `scan_line` per line; a hit replaces the line. Test with a deny-list in env `PII_DENYLIST`, and mutate by skipping the scrub. Tool results are user-type records in session JSONL: only user records with text reset the step list.
