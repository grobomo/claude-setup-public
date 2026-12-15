# Lesson: a test nobody runs is worth nothing; guard the lists (#473)

14 test files were in no list (local conf or CI), so for weeks nothing ran them. All but one still passed. A test that names every other test, `tests/test_no_orphan_tests.sh`, now fails when a new test file is in none of local-tests.conf, the CI workflow or tools/ci-only-tests.txt.

Check: add a tracked `x/tests/test_x.sh`; the guard must fail and name it.

Source: command output cited in card #473 and PR #279 "Plan": the 14 files were found with the card's grep one-liner (`git ls-files 'tests/test_*.sh'` checked with `grep -F` against local-tests.conf and test-modules.yml). Each was then run alone: 13 passed (rc=0), 1 failed (`test_enable_ssh_key_only_login.sh`: "FATAL: run as root").
