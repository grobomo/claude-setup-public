# Lesson: let the installer answer "what did you copy" (#893)

To alert on stale installed copies, ask each installer (`--check-copies`) instead of keeping a second list in the check. check-installed-copies.sh finds installers by a marker line (`# installed-copies: --check-copies`), so a new installer joins by adding the marker and the flag, and the list cannot drift from the copy commands.

Rule: a new installer that copies (not links) a repo file adds a row to wiki/inventory/installed-copies.md and a re-sync (deploy-main, unit-drift or the marker).

Check: change the source of an installed copy in a temp repo and see the alert; change an unrelated file and see none (modules/monitoring/health-checks/tests/test_check_installed_copies.sh).
