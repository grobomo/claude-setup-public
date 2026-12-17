# Lesson: `dnf check-update` exits 100 when updates are pending, so a `set -e` script must catch its exit code, not test it with `if` (#1039)

`dnf check-update` uses its exit code as the answer: 0 = nothing to update, 100 = updates available, 1 = error (`man dnf`, section check-update). In a script with `set -e`, a bare call stops the script on 100, and `if dnf check-update; then` merges "pending" and "error" into one "no". To tell the three apart, capture the code: `rc=0; dnf -q check-update >/dev/null 2>&1 || rc=$?`, then `case "$rc"`. The `|| rc=$?` keeps `set -e` from firing and keeps the real number.

The same pattern fits any tool whose non-zero exit is not an error (`grep` 1 = no match, `diff` 1 = files differ, `systemctl is-active` 3 = inactive).

Check: a fake `dnf` that exits 0, 100 and 1 gives three different lines (tests/test_install_prereqs.sh tests 17, 20, 21).
