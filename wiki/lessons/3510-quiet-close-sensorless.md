# Lesson: a state with no exit needs a time-based exit, and the scan must visit that state (#3510)
Topics: pain

A sensorless case sat in verifying forever. Two causes: no rule to leave it, and the responder skipped any case not in open/runbook, so a rule in verify.py alone would never run. Check that the loop reaches the state before adding the exit.
