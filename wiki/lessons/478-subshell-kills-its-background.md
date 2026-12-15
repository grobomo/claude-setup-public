# Lesson: a test subshell that starts a background holder must kill it before it exits (#478)

The watchdog test holds the manager lock with `flock LOCK sleep 600 &` and kills it in `unhold`. I wrapped one new test in `( ... ) >file` to unset a variable for it. The subshell ran `reset`, which started its own holder; the subshell then ended, its `HOLD` variable went with it, and the outer `unhold` never saw that pid. The orphan kept the stderr pipe open, so `bash test.sh 2>&1 | grep` hung for 10 minutes (until `sleep 600` ended), and two orphans were left on the server.

Fix: end the subshell with `unhold`, and send its stderr to the file too (`>file 2>&1`), so no orphan can hold the caller's pipe.

Check: after a test run, `pgrep -af "sleep 600"` shows nothing from the test's temp dir; a run that takes far longer than usual (here 21 s) means a pipe is held open by a background child.
