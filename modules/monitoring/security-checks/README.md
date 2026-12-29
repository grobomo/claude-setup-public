<!-- Index: security-checks README || the daily security runner: files, pass/fail meaning, how to run (#2461) -->
# Security checks

One daily runner (#1863, part of #1728) runs its jobs under one lock, plus a cert renewal every 20 days. A job's own env file is loaded only for that job.

## Pass or fail

Per job exit code: 0 = pass. 1 = finding (a card is already opened; not a failure). 2 or more = the job failed hard: the runner prints "NAME failed (exit N)" to stderr, goes on with the next job, and exits 1 at the end. A job with no env file prints "NAME not installed, skipping" (counts as pass). If the lock is held: prints "another run holds the lock, skipping", exit 0.

## Files

- `run-security-checks.sh`: the runner. Jobs: sysadmin-scan first (modules/monitoring/sysadmin-scan; exit 1 = findings carded, #3972). Exit 0 = every job passed or found something; exit 1 = at least one job failed hard. Jobs: cloud-cert, repo-fingerprints, token-inventory, leak-scan (last, slowest), renew-server-cert.
- `install-security-checks.sh`: installs the units below into the user systemd dir and removes the old per-job timers. Prints the timer line = installed. `--dry-run` changes nothing. Refuses to run as root.
- `security-checks.service`: oneshot that runs the runner. Fail = runner exit 1, which fires the unit below.
- `security-checks-failed.service`: logs "a security check job failed hard" at error level (tag `security-checks-failed`). Seeing that line = a job failed. It also writes a level 1 `jobs` line to the master log (`tools/master-log`, #2917).
- `security-checks.timer`: daily, up to 1 h random delay, catches up after downtime.
- `tests/`: holds `test_security_checks.sh`: tests the runner with fake jobs. Pass = exits 0 with no FAIL line.

## Run by hand

From the repo root:

```
D=modules/monitoring/security-checks
$D/run-security-checks.sh
echo "exit $?"
bash $D/tests/test_security_checks.sh
```

See the last run: `journalctl --user -u security-checks`.
