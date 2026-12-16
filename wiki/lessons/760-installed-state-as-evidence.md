# Lesson: when root-only logs can't be read, use installed state as evidence (#760)

**Lesson:** a worker cannot read root-only logs (gsu run output, journal). To check that a root step took effect, read state the worker can see: a sha256 pin matching the installed file, `rpm -q PKG`, `grep psi=1 /proc/cmdline`. Say in the PR that this is weaker evidence: it shows the end state, not that this step produced it.

- Seen 2026-12-16 (#760): steps 6 and 616 were checked by pin match, earlyoom by rpm, PSI by /proc/cmdline, so the applied .steps files could be retired.
- Gotcha: a branch name that is fixed per card set makes a re-run fail with a non-fast-forward push. Add a timestamp.
- Check: the command's output matches the expected value, and the PR names the check as installed-state evidence.
