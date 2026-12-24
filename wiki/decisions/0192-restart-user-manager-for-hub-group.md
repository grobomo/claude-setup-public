# 0192: install-hub.sh restarts a user manager that lacks the hub group (#2553)
<!-- Index: 0192 install-hub.sh restarts a user manager that lacks the hub group -->
Topics: deploy-and-services security

Status: accepted, 2026-12-23. Part of #1728.

## Context
A process keeps the groups it started with. `usermod -aG claude-hub` changes /etc/group, but a user manager (`user@UID.service`) that was already running keeps its old Groups: line (`/proc/PID/status`), and so do the services it starts. The manager account's user manager ran since Dec 15 without the hub gid, so the hub socket answered Errno 13 and Phase 5 was blocked (#2553).

## Options
1. Reboot. Always works, but stops every account for a group change.
2. `loginctl terminate-user`. Launchpad bug 1811295 names it as a fix, next to `systemctl restart user@<UID>`. Not chosen: it ends every login session of the account, wider than option 3.
3. Restart `user@UID.service` only when its MainPID lacks the gid, then read the Groups: line again; still missing -> stop with "reboot".

## Choice
Option 3, in install-hub.sh after the hub start. A manager that already has the gid is never restarted. PID 0 (no manager running) needs nothing: the next start reads /etc/group. Reboot is the fallback, printed with exit 1.

## Why
Smallest blast radius that fixes the cause: one account's user units restart, and claude-wake.timer starts the manager session again. The second read proves the fix instead of assuming it.

## Sources
- https://bugs.launchpad.net/bugs/1811295 (read 2026-12-23)
