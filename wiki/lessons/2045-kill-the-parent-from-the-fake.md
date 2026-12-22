# Lesson: to test kill-and-resume, let the fake command SIGKILL its own parent (#2045)
Topics: testing shell-and-scripts

A resumable script (promote) is only proven if it dies between two steps and the re-run ends in the same state. No test hook is needed in the script: each step runs a configured command as a direct child, so the fake can `kill -9 $PPID` once (a marker file makes it fire once). For steps that talk to a fake hub on a Unix socket, read the caller pid from SO_PEERCRED and kill it after answering. The window that matters is "side effect done, state not yet saved" (the epoch bump): there the re-run must adopt the effect, not repeat it, and only on a re-run, never on a fresh run that lost a race.

Check: run the kill test with the adopt guard removed (`resumed and`): the lost-race test fails.
