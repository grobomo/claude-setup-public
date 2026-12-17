# Lesson: to stop a mirrored state from flapping, delay only the leaving edge and keep the entering edge instant (#968)

Now mirrors the task lines (#219). Every focus switch moved two cards (one in, one out), and switching back moved them again: 3460 flaps in 7 days. Delaying the task lines themselves would also delay cards entering Now, and change a rule three other tools share. Delaying only the exit (a card leaves Now after its line has been gone 30 min) keeps the board quick to show new work and makes a switch-and-back write nothing.

Two traps on the way: a new default (grace 30 min) silently changed other test suites that call the same command, and one of them wrote the real state file because the new path had no test override. When you add state or a default to a shared tool, grep every test that runs it and pin both (here NOW_GRACE_MIN=0 and BOARD_GONE).

Also check every alarm that measured the old timing: the status-now health check allowed 1800 s, which the grace alone would exceed.

Check: `bash tests/test_board.sh | grep 34g` (grace paths), then after a day `tools/report-card-flow` flaps per day.
