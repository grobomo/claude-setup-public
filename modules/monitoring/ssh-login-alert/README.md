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

## First time
    cd ~/claude-setup/modules/monitoring/ssh-login-alert
    sh install-ssh-login-alert.sh OWNER/PRIVATE-REPO
Then on GitHub: open the "SSH logins" issue and make sure you are
subscribed, with GitHub Mobile notifications on (see the note above).

## Check it worked
    systemctl --user list-timers post-ssh-logins.timer
    journalctl --user -u post-ssh-logins -n 5 --no-pager
Log in by SSH from another terminal; within about a minute a comment
appears on the issue.

## Needs
- gh logged in; `systemctl --user` working (linger on for no-login runs).
- Your user can read sshd's journal: groups wheel, adm or
  systemd-journal (man journalctl).

## Undo
    systemctl --user disable --now post-ssh-logins.timer
    rm ~/.config/systemd/user/post-ssh-logins.*
