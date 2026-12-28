# Lesson: a hash chain alone cannot see a cut at its end (#3733)
Topics: comms-app security

Each line holds the hash of the one before, so an edit or a cut in the middle breaks the next link. Cutting the LAST line leaves a valid chain. Keep a small head file (line count and last hash) and compare on every read. Check: the test cuts the last line and expects the read to fail.
