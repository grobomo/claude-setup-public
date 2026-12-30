# Lesson: a placement label needs both directions in may(), and a test that proves each path (#3775)
Topics: workers

`this-host` (#1217) keeps a card off remote workers. `remote-host` is the mirror: the router starts such a card only on a remote worker (log line "#N remote-host: remote only", why-code L). Put the check in the one function every start path ends in (may()): assign, the P0 borrow and the spare pin-card overflow all pass through its last return, so one condition covers all three. The test drives each path with a fake local worker and a fake remote worker, plus a control card without the label for each path, so a test that never reaches the path cannot pass by accident.

Check: `bash tests/test_route_remote_host_label.sh`.
