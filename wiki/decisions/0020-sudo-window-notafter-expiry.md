# 0020: sudo window: sudo itself enforces the end time (NOTAFTER)
<!-- Index: 0020 sudo window: sudo itself enforces the end time || (old name; now "gsu run", see 0030) -->

Status: accepted (Claude, 2026-12-06 20:58 CST; user put Claude in
charge of approach). Adds a layer to 0013; does not replace it.
Install needs the user's `gsu` (root-owned copy).

## Context (checked on the server)
- Window 20261207-024134 opened 20:41:34 CST for 5 min. Its expiry
  timer never fired; only the reboot at 20:49:59 stopped it and boot
  cleanup removed the grant. Grant = `NOPASSWD: ALL`, so about 3 extra
  minutes of open root (last sudo command 20:42:35; none after).
- During the window the maintenance job upgraded systemd 257-23 ->
  257-33; PID 1 re-executed at 20:44:46 and 20:45:26 and reloaded twice.
- Tests on the user manager: a 40 s transient timer survived both a
  `daemon-reload` and a same-version `daemon-reexec`. Root cause not
  proven; best guess: the re-exec into the new version. Not reproducible
  without root, so not chased further.

## Options
1. Find and work around the systemd cause: unproven, and the next
   failure mode would be another one.
2. A second root timer/cron that checks END: still systemd/cron.
3. `NOTAFTER=<end>Z` in the sudoers rule: sudo refuses after the end
   by itself, whatever happens to timers. Chosen.

## How
`grant` writes `USER ALL=(ALL) NOTAFTER=YYYYMMDDHHMMSSZ NOPASSWD: ALL`
(UTC, so time zone changes cannot shift it; visudo still checks it).
The timer still removes the file and runs the audit; boot cleanup stays.
CI test 18 stops the timer by hand and checks sudo refuses after the end.

## Sources
- sudoers(5), section Date_Spec, sudo 1.9.17p2 on this server
  (`man sudoers`).
- Journal of boot -1 (`journalctl -b -1 _PID=1`), dnf.rpm.log.
