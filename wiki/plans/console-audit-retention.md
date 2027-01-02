# Plan: keep customer console lines on the runner host within retention_days (#5409, part of #1199)
<!-- Index: Console audit retention on the runner host || #5409, plan only, no host file changed -->

Status: proposed; build card 1 first half done (#5427: the socket in the sender role; mounting it as /dev/log is the next part). Record: [decision 0357](../decisions/0357-console-audit-retention.md).

## Problem
The terms promise the action log is deleted after the consent profile's `retention_days` (30 in the current profiles; [terms-and-risks](../legal/terms-and-risks.md)). The box sends each action line to syslog (tag console-runner, facility local1, `modules/console-runner/log_sender.py`) through the host `/dev/log` mounted by `modules/console-runner/start-console-session.sh`. So the line rests in more places than the session dir. Every copy must be gone once retention_days pass; the rest of the host journal keeps its lifetime.

## Where a line rests
| Place | Lifetime | Set by |
|---|---|---|
| host journal (persistent) | size only: SystemMaxUse=1024M, no age limit, so it can outlive 30 days | /etc/systemd/journald.conf.d/99-linux-system-roles-journald.conf, decision 0015 |
| host syslog files (/var/log/messages: rsyslog imjournal plus a `*.info` rule catches local1) | logrotate global: weekly, rotate 4, so 28 to 35 days; the rsyslog logrotate stanza sets no own count | /etc/rsyslog.d/30-output-files-local_files.conf, /etc/logrotate.conf, /etc/logrotate.d/rsyslog |
| session dirs (log and page-text files) | pruned after retention_days by the daily clock job | modules/console-runner/start-console-session.sh prune, modules/clock/jobs.d/console-runner-prune (#3549, #3714) |
| log host copy | logrotate of /var/log/remote on the log host: its count is not set by this repo | wiki/plans/log-forwarding.md (roles vps_log_receiver, vps_log_sender) |

The log host copy is wanted (it survives a wiped runner host), so it must be pruned by age too, at most retention_days.

## Unknowns (need root; not checked here)
- Whether /var/log/messages holds console-runner lines now: as root `grep -c console-runner /var/log/messages*`, and read /etc/logrotate.d/rsyslog.
- Oldest live journal entry: `journalctl --header`.
- The log host rotation count.
The choice below does not depend on the answers: it removes the local lines at the source.

## Options
Scored on three points: log host copy arrives (A), rest of host journal keeps its lifetime (B), no customer line outlives the smallest retention_days (C).
| Option | A | B | C |
|---|---|---|---|
| 1. host-wide journald MaxRetentionSec = smallest retention_days | yes | no: every service line is cut to 30 days, against decision 0015 | journal yes; /var/log/messages still 35 days, so no |
| 2. box-only rsyslog socket mounted as /dev/log, forwards to the log host, writes nothing locally | yes | yes: the host journal never sees the lines | yes locally; the log host copy needs its own age rule |
| 3. journald namespace for the box with its own MaxRetentionSec | yes if rsyslog reads the namespace | yes | journal yes; imjournal reads only the default journal, and a copy in /var/log/messages would need more rules |

## Research
Reddit (r/sysadmin, query: keep one service's syslog lines out of the host journal and /var/log/messages): three threads came back, all on other topics (a ticketing-vendor outage, a kernel mitigation, Windows RDS sign-in), none on syslog sockets or journald namespaces, so the tally is 0 for, 0 against and no option changes. Docs: RHEL 10 remote logging guide (as in log-forwarding.md); systemd-journald.conf(5) MaxRetentionSec; systemd-journald@.service(8) namespaces.

## Pick
Option 2, plus an age rule on the log host. Reasons: nothing local to expire, so no copy can outlive retention_days by mistake; the host journal is untouched.

## Build cards, in order
1. A box-only rsyslog socket (own config under /etc/rsyslog.d, omfwd to the log host, no omfile), and mount it as /dev/log in start-console-session.sh. Tests: a line sent through it reaches a fake receiver and appears in neither journal nor /var/log/messages.
2. Log host: an age rule for the console-runner files (`maxage` = smallest retention_days) in the receiver role. Test: a file older than the age is removed.
3. Remove the old console-runner lines: after card 1 the journal and messages copies age out (messages in 35 days, journal by size); if the customer terms need them gone sooner, a manual vacuum is a manager step with sudo.
4. Live check: the unknowns above, recorded on the card.

## Phases
1. A box-only rsyslog socket mounted as /dev/log (build card 1 above).
2. Log host age rule for the console-runner files (build card 2).
3. Remove the old console-runner lines (build card 3).
4. Live check of the three host unknowns, recorded on the card (build card 4).
