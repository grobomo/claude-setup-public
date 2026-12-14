# Lesson: a host you cannot reach is "unknown", never "gone" (#356)

The router frees a card when its worker process is gone. With a remote worker, "I cannot ask" looks the same as "not running" if you only test for a live pid. Freeing then would start a second copy of the card when the host comes back. Same for a start whose answer timed out: it may have started.

Rule: a remote check has three answers (running, ended, unknown). Unknown keeps the row and starts nothing; the next status decides. A start that timed out keeps a row with pid 0 and is adopted from the next status. Compare pid and start time only with numbers from the same machine.

Check: tests/test_route_remote.sh E1-E7, F1-F5; mutants that turn "unknown" into "gone" fail them.
