# Lesson: a card-repo audit that scans text misses python tools, so test the repo each tool really uses (#1697)
Topics: workers shell-and-scripts

check-queued-cards and report-ci-health were never on the audit allowlist (they call gh through a helper, not a literal `gh issue ...`), yet both read a hard-coded repo variable. The audit is only a grep; the real proof is a split fixture (worker repo o/work, manager repo o/mgr) and a log of which repo each tool touched. Mutating the resolver call (manager for worker and back) made the test fail both ways.

Check: `bash tests/test_card_repo_resolver_readers.sh`.
