# Lesson: a lint of live data must pass on zero matches; prove the matcher on a fixture (#4928)
Topics: testing workers

"Assert at least one match" on live data breaks when the data is legitimately retired (PR 4172). Put the count assert on a fixture under tests/, and let the live lint pass with zero. Also: an automated PR needs its tests run BEFORE it opens, not in CI.
Check: tests/test_retire_pr_gate_4928.sh (a), (c).
