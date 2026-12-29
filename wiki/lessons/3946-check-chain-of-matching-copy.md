# Lesson: a copy that equals the local log proves nothing if the local log's own hash chain is broken (#3946)
Topics: security testing
<!-- Index: Lesson 3946: verify the hash chain, not only the copy match || log_sender check -->

Comparing two copies only shows they agree. log_sender.py check now also verifies every hash and prev link (re-implemented, since python -I cannot import console_runner). A broken link exits 1; a line with no hash exits 2 with one "check:" line.
