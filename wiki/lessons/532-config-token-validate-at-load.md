# Lesson: a new option in an old config format goes in a reserved token, checked at load, and the test proves old lines still parse (#532)

Card #532 needed a per-check timeout in `checks.conf`, whose lines end in free ARGS passed to the check script. A 7th column would break every old line (ARGS are already the tail). A reserved token `TIMEOUT=N` among the ARGS keeps old lines valid: the runner removes it before calling the script, so no script sees a new argument.

Two details made it safe:
- Validate at load, not at run time. A bad value (0, 901, 2.5, twice) is a manifest error that `--list` shows, and the line is skipped like any other bad line. A run-time error would only appear when the check came due, hours later.
- A max (900 s) tied to the outer limit. The systemd unit had `TimeoutStartSec=10min`; a 900 s check would be killed by systemd mid-run, with no "timed out" message. The outer stop had to move above the new max (`man systemd.service`: for `Type=oneshot` the timeout is off by default, so the explicit value is the only stop).

Check: one test per bad value class, one that the token is not passed on (`args: a b`), and one that a line without the token still gets the default. Mutants: ignore the token, drop the max, pass the token through; each must fail a test.
