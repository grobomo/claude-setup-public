# Lesson: keep a secret out of argv with shell builtins, and test it with PATH shims that log every command's args (#3213)
Topics: security testing
<!-- Index: Lesson: secret out of argv, tested with PATH shims (#3213) -->

- Any process can read another's command line (`/proc/PID/cmdline`), so a secret passed as an argument leaks to every local user. `read` and `printf` are shell builtins: they run in the shell, no exec, no argv. `wc -c < file` counts a length without naming the content.
- Test without strace (not installed here): put wrapper scripts first on PATH, one per external command, that append `NAME $*` to a log and `exec` the real binary. Then `grep -F "$token" log` must find nothing. Example: tests/test_install_pain_canary.sh.
- A shim only sees commands found through PATH; a call by absolute path skips it, so the script under test uses plain names.
