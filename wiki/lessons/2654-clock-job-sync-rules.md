# Lesson: a clock job that wraps a check-then-fix tool tests best with the tool's own env overrides (#2654)
Topics: clock testing
<!-- Index: Lesson 2654 || wrapping sync-worker-rules in a clock job -->

The job runs check, then `--fix` only on exit 1. The test reuses the tool's RULES, BLOCK and WORKER_RUN overrides with a fake runner that logs each call, so "one copy, then none" is counted, not guessed. A mutation that drops `--fix` fails 6 checks.
