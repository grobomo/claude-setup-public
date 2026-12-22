# Lesson: an alert route needs a test where a channel fails, not only one where it works (#2093)
Topics: deploy-and-services shell-and-scripts

The first test of the preflight alert only used a working file channel, so a mutation that made the script exit 0 on a failed channel was NOT CAUGHT. A second case with an unwritable channel caught it.
- Rule: for every "tell a person" path, test the happy send, the no-channel case and the failing channel; mutate the exit code.
- `systemd-analyze --user verify` must run with a throwaway XDG_RUNTIME_DIR (a hook blocks it otherwise).
