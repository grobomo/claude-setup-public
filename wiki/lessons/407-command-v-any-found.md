# Lesson: `command -v a b` succeeds if any one is found, and `x && y` hides a failure from `bash -e` (#407)

A CI guard meant to fail when a tool went missing passed anyway, twice. `command -v systemctl visudo useradd` returned 0 with visudo and useradd hidden, because bash returns success when at least one name is found (seen here: `command -v ls nosuchcmd` gives 0). And `python3 -c pass && sudo -V` under `bash -e` does not stop the step when python3 fails: errexit ignores a failure on the left of `&&` (bash manual, "The Set Builtin", -e). Fix: one check per line, or a loop with one `command -v "$c"` per name.

Check: break the guard on purpose (hide a tool, here in an `unshare -rm` sandbox) and see the step exit non-zero.
