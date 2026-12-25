# Lesson: log the outcome after the work, never let the log call change an exit code (#2934)
Topics: deploy-and-services shell-and-scripts
<!-- Index: Lesson 2934: failover and backup master-log lines || best-effort, after the work -->

- A run that has many exit points (config-snapshot) is wrapped, not edited at each exit: catch SystemExit, log, re-raise.
- Test a promote without a hub by pre-writing promote.state with every step done but the last.
- Write the line only for a real outcome: a refused (`--go` missing) or dry run writes nothing.
