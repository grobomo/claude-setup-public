# modules/watchdog/checks.d: watchdog checks (#2457)
<!-- Index: watchdog checks.d README || the six watchdog check scripts, exit contract, how to run them -->

watchdog.py runs every executable here in sorted order, each with a 60 s limit. Exit 0 means ok. Any other exit is a fail, and the first output line is the reason. Two fails in a row start a repair run (see ../README.md). Part of #1728.

## Files
- `backup-fresh`: fails if the backup-ok stamp in DEADMAN_DIR is over 35 min old. No stamp counts as ok.
- `disk-and-memory`: runs the monitoring health check for disk and RAM, failing at 90 percent.
- `last-tick`: fails if the clock's root-owned stamp (CLOCK_STAMP) is missing, bad, or over 25 min old.
- `seed-fault`: fails while the seeded-fault marker (SEED_FAULT_MARKER) exists. Only a root test step creates it.
- `user-lane`: fails if the lane account's cleanups.timer (WATCHDOG_LANE_USER) has not fired for 10 min, by systemctl output only. Skipped (ok) when WATCHDOG_LANE_USER is unset.
- `vps-alive`: runs deadman-ping vps-alive; fails if the VPS has not pushed vps-ok in 35 min.

## Install and run
Nothing to install: the files are read in place. They are drafts until phase 5 (installing the watchdog needs a root run by a manager, see ../README.md).

Run one by hand as any user, then look at its exit code:
```
sh modules/watchdog/checks.d/last-tick
echo $?
```
0 and a one-line message means it works. Some checks read paths that exist only on the live host, so a fail elsewhere can be expected.
