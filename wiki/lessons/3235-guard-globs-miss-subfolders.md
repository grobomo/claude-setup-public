# Lesson: a guard that lists files by a glob must match every folder depth, or new folders silently escape it (#3235)
Topics: testing shell-and-scripts

The orphan guard (#473) and the steps-reader rule (#2214) matched only `tests/test_*`. Tests in `tests/runner/` and other subfolders were never checked: 7 ran from no runner, and one (tests/runner/test_read_worker_user_bus.sh) failed unseen after wiki/queue/2814.steps was retired.

- Rule: when a guard lists files, match `tests/(.*/)?test_*` and add a case with a file one folder down.
- Gotcha: matching a name by substring lets `test_loop_two` stand in for `test_loop`; use `grep -w` and test that pair.
