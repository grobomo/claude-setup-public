# monitoring/ssh-login-alert

Every successful SSH login becomes a comment on one issue in a PRIVATE
GitHub repo, @mentioning you. A login that was not you = a break-in.

GitHub never notifies you about your OWN activity (GitHub docs,
notification settings), so if the server posts with your token,
the @mention does NOT ping you. For a phone push, the token must
belong to another account (e.g. a machine account; claude-comms#6).
Plan and why: wiki/plans/logging-next.md (option 3).

How it works: a 1-minute user timer runs `post-ssh-logins.py`. It reads
sshd's journal since a saved cursor (bookmark), posts ONE comment per run
(several logins batched), then moves the cursor. If GitHub is down the
cursor stays, so the next run retries: alerts are late, never lost.
Failed/invalid attempts are not posted (bots try all day). A PASSWORD
login gets a loud warning: with key-only login on, it should not happen.

Safe by design: nothing changes in sshd or PAM, so it cannot block or
break a login. Alerts hold IPs and usernames: the installer refuses a
public repo.

## Parts
- `post-ssh-logins.py`: reads sshd's journal since a cursor and posts one comment per run.
- `install-ssh-login-alert.sh`: user installer: units and timer for the alert.
- `login-alerts.service`, `login-alerts.timer`: the user units that run the alert every minute.
- `login-alerts-failed.service`: started when `login-alerts.service` fails; leaves the cause for the health check. It also writes a level 1 `jobs` line to the master log (`tools/master-log`, #2917).
- `copy-sshd-accepted.py`: root job that copies only sshd "Accepted" lines to a file the alert can read.
- `install-sshd-accepted-copy.sh`: root installer for the copier and the folded root timer.
- `run-login-jobs`: runs several small jobs in order under one lock, from one timer and service.
- `login-root-jobs.service`, `login-root-jobs.timer`: the root units (every 30 s) that run the copier and the WireGuard snapshot.
- `login-root-jobs-failed.service`: started when `login-root-jobs.service` fails; writes the cause to the journal. It also writes a level 1 `jobs` line to the master log of USER (runs as USER via the installer's drop-in, #2920).
- `check-login-root-jobs.sh`: read-only check that the root timer is active, after the root install.
- `tests/`: offline tests for the scripts above.

## First time
    cd ~/claude-setup/modules
    cd monitoring/ssh-login-alert
    R=OWNER/PRIVATE-REPO
    sh install-ssh-login-alert.sh $R
Then on GitHub: open the "SSH logins" issue and make sure you are
subscribed, with GitHub Mobile notifications on (see the note above).

## Check it worked
    S="systemctl --user"
    J="journalctl --user --no-pager"
    $S list-timers login-alerts.timer
    $J -u post-ssh-logins -n 5
Log in by SSH from another terminal; within about a minute a comment
appears on the issue.

## Needs
- gh logged in; `systemctl --user` working (linger on for no-login runs).
- Your user can read sshd's journal: groups wheel, adm or
  systemd-journal (man journalctl).

## If it cannot read the journal (#369)
Without that group, journalctl says "No entries" and exits 0, so the
alert would go silent. The script checks for this (journalctl's "not
seeing messages" hint, or wtmp logins the journal does not show).
Then it posts a WARNING on the issue once a day, posts logins from
wtmp instead ("from wtmp, key unknown"), and exits 1, so
`systemctl --user --failed` shows it. Fix the group; when the journal
is readable again, those logins are posted once more from the journal.

## Key fingerprints without journal access (#370, decision 0060)
Instead of giving the account the whole journal, a root timer
(`login-root-jobs.timer`, every 30 s; one folded timer with the WireGuard snapshot job, #1862) copies ONLY sshd "Accepted"
lines (3 fields: time, cursor, message) to
`/var/lib/claude-sshd-accepted/accepted.jsonl`: root:GROUP, mode 0640,
dir 2750, trimmed to the newest 2000 lines over 1 MiB. The alert reads
that file when the journal is closed to it: key fingerprint included,
no warning, exit 0. If wtmp has a login the file lacks (copier dead),
the #369 wtmp fallback and warning run as before.

Install (root; in a gsu plan, one line):
    sh install-sshd-*-copy.sh USER
Check: `systemctl status login-root-jobs.timer`, then
`tail -n 1 /var/lib/claude-sshd-accepted/accepted.jsonl` as USER.
Undo: `systemctl disable --now login-root-jobs.timer`, then
`rm /etc/systemd/system/copy-sshd-accepted.*`.
Tests: tests/test_copy_sshd_accepted.sh (fake journalctl, fake root).

## Undo
    S="systemctl --user"
    T=login-alerts.timer
    $S disable --now $T
    cd ~/.config/systemd/user
    rm post-ssh-logins.*
