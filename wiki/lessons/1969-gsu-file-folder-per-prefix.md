# Lesson: a gsu-file DEST folder is created only if that exact folder is an allowlist prefix, so a nested tree needs one prefix per folder (#1969)
Topics: gsu

tools/approval-queue writes `install -D` only when `dirname(DEST)/` is itself a `file-prefix` line (#1052); a deeper folder under a prefix is never made, and the install fails on the host. Pinning a module tree (here /opt/claude-setup/modules/clock, watchdog, watchdog/checks.d, deadman, ...) therefore needs one prefix line per folder. Check: build the plan with the real steps file on a throwaway repo (tests/test_queue_1969_steps.sh) before queueing.
