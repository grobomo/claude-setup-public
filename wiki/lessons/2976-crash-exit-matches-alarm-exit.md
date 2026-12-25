# Lesson: a "writer is missing" test must run where a Python crash (exit 1) differs from the expected exit (#2976)
Topics: testing shell-and-scripts

check-repo-fingerprints.py exits 1 for "change found", and an uncaught Python exception also exits 1. A check "missing writer: exit still 1" on a mismatch run passed even with the exception handler broken (mutation NOT CAUGHT). Running the same case on a clean run (expected 0) catches it.

Also: `tools/master-log` drops level 0 lines, so a level 0 event is tested with a fake MASTER_LOG_CMD that records its arguments, not by reading master.jsonl.

Rule: for best-effort side calls, test the failure on a path whose expected exit code is not 1.
