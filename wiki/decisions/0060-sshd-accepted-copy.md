# 0060 Copy only sshd "Accepted" lines for the login alert (#370)
<!-- Index: 0060 Copy only sshd Accepted lines for the login alert (#370) || proposed -->

Status: proposed 2026-12-14 (needs one gsu window; the user approves the plan)

## Context
Since 2026-12-09 Claude's account cannot read sshd's journal, so SSH-login alerts lost the key fingerprint (#369 added a wtmp fallback without keys).

## Options
A. `gpasswd -a claude systemd-journal`: the account reads ALL journal lines (read-only). One command, but a compromised Claude account sees every service's logs.
B. A root timer copies only sshd "Accepted" lines (3 fields) to a file the account can read.

## Choice
B (manager pick on the card, least privilege).

## Why
- The alert needs one kind of line. B gives exactly that; A gives everything.
- Cost: 4 files (copier, unit, timer, installer) and a 30 s delay. All tested without root.
- The unit runs as root but sandboxed: only CAP_DAC_READ_SEARCH, read-only filesystem except its own dir, no network, no home.
- The copy holds IPs, usernames and key fingerprints (not secrets); it is 0640 for one group, not world-readable.
- If the copier dies, the alert notices (wtmp has a login the file lacks) and falls back to #369's warning.
- Rejected: A (too broad); a long-running `journalctl -f` service (a crash loses lines; cursor file is written only on exit, man journalctl `--cursor-file`).

## Sudo plan (to run as one gsu window)
    $ gsu-run sh REPO/modules/monitoring/\
      ssh-login-alert/\
      install-sshd-accepted-copy.sh claude
    $ gsu-run systemctl status \
      copy-sshd-accepted.timer
Each gsu line is really one line (joined at the backslashes); REPO = the clone path. The installer needs no other root step.
