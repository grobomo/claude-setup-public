# 0143: A red main after a PR merge files a revert card
<!-- Index: 0143 Main-red revert card || tools/check-main-red files one card per red main head after a PR merge (#1592) -->

Topics: workers
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, modules/claude/continuous-work/run-merge-sweep.sh:11); was proposed (card #1592, P0 #1420 step A3; split from decision 0141)

## Context

Decision 0133 promised an automatic revert card when a merged PR breaks main. Decision 0134 covers tier P merges followed by an alarm only. With auto-approve outside tier S (0141) a PR can merge without the manager looking, so a red main needs its own safety net.

## Options

1. Extend the alarm agent: needs a log of every merge, and only sees breakage that raises an alarm.
2. A small check on the head of main: read the check runs, and when all are done and one failed, file a card naming the PR from the commit subject "(#N)".
3. Auto-revert with no card: a script that merges is the wrong place for that call.

## Choice

Option 2: tools/check-main-red, run at the end of each merge sweep (run-merge-sweep.sh, best effort). One Queued worker-ok P1 card per head sha (marker in STATE_DIR/main-red/). The card says to check the cause first and revert only if the PR caused it. Pending checks, green, no checks, a head that is not a PR merge: nothing. Rollback: AUTO_REVERT_CARD=0.

## Consequence

A flaky red main files a card the worker closes with a reason; cheaper than a missed breakage.
