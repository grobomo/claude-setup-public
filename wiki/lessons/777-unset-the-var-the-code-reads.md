# Lesson: a test must unset every env var the code under test reads (#777)

tools/check-test-env-leaks (#770) ran the suites that name tests/*.sh twice, once with the odd values for nine inherited vars and once without. Four of about 85 leaked: test_board.sh (QA_HOURS), test_board_rank.sh (BOARD picks the tool), test_route_merge_green_prs.sh (PUBLIC_REPO beats board.env), test_run_local_tests.sh (RUN_LOCAL_TESTS_NICE). Each fix is one `unset` at the top of the test; the code under test is untouched.

Check: for a test of a tool, grep the tool for `os.environ` / `${VAR` and unset each one the test does not set itself. Prove it with `env VAR=odd bash tests/test_x.sh` and a mutation that removes the unset.
