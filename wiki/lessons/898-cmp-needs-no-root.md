# Lesson: a stale-copy alert for root-owned files needs no root (#898)

A root-owned install folder is usually world-readable, so the user-level hourly check can `cmp` it against the repo. The installer's `--check-copies` branch must come BEFORE its `id -u = 0` guard, and the file list must be one variable shared by the copy loop and the check, so they cannot drift.

Rule: when marking a root installer with `# installed-copies: --check-copies` (#893), put the check above the root guard.

Check: modules/system/maintenance/tests/test_check_copies.sh (runs without root; a mutation that inverts the cmp is caught).
