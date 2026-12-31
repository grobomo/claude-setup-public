# Lesson: the approval queue plans numbered cards only, so a run's steps files need real card numbers (#1296)
Topics: workers security

A steps file named for a made-up key (dl-...) can never reach Pending approval: tools/approval-queue reads only wiki/queue/N.steps for a card number N. When a plan needs several runs in order, make one card per file, each blocked on the one before. Check: `tools/approval-queue plan N` on the real number (tests/test_assisted_console_run_roles.sh does it for every file).
