# Lesson: an orphan-test guard that only knows *.sh lets *.py tests rot (#801)

The guard from #473 (tests/test_no_orphan_tests.sh) matched only `tests/test_*.sh`. Ten Python tests under modules/comms-app/tests were run by nothing; one (test_fetch_network_drop.py) failed on main for a while and nobody saw it (found by the #796 worker). A guard is only as wide as its file pattern: when a new kind of test appears, widen the pattern in the same change.

Fix: the guard now also matches `test_*.py`; the ten were mapped in tools/local-tests.d/comms-app-py-tests-801.conf, which the CI local-tests job (#764) runs on every PR that touches modules/comms-app/. The failing test needed a real `.catch` on the "How to test" fetch.

Check: `bash tests/test_no_orphan_tests.sh` prints "none orphaned"; add a `test_x.py` under a tests/ dir with no mapping and it prints FAIL.
