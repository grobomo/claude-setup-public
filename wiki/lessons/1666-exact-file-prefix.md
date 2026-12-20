# Lesson: a test-map prefix that names a file must match only that file (#1666)
Topics: testing
<!-- Index: Lesson 1666: exact-file prefixes in run-local-tests || tools/cl overmatched tools/claim_gate.py -->

- run-local-tests matched conf prefixes with startswith, so `tools/cl` also ran the lock test for `tools/claim_gate.py` and `tools/claim-gate`.
- The lock test needs `systemctl --user`; worker sessions have no user bus, so unrelated pushes failed (P0 #1420, #1661).
- Rule: a prefix that is an existing regular file matches only that path; dirs and partial names still use startswith.
- Tests that need a user bus print `skip ...` when there is none instead of FAIL.
