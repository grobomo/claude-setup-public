# Lesson: a README in a folder that a test or loader lists file by file must be skipped there, or the docs break the build (#2454)
Topics: testing wiki-and-docs

Card #2454 added README.md to modules/pain/sensors/. tests/pain/test_sensor_pairing.py lists every file there and wants a catalog kind for each, so the new README failed it ("README.md: no kind names it"). verify.py was safe: it runs only names matching `^[a-z0-9-]+$`, and the dot in README.md never matches.

Check: before adding a file to a code folder, grep for `listdir` or a glob on that folder; skip the doc file by name there, with a mutation that proves the skip is needed.
