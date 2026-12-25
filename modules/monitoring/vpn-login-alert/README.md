# monitoring/vpn-login-alert

A post on one issue in a PRIVATE GitHub repo when a WireGuard (VPN)
peer connects: its first handshake ever, or one after more than 1 h
without any. Alerts arrive within about 1 min. Plan and why:
wiki/plans/vpn-login-alert.md (#169).

WireGuard keeps no connect log, so a "login" is a handshake. A
phone that is on the VPN but idle for over 1 h (no traffic, no
keepalive) also counts as "back" when it next sends something.

## Files
- `install-vpn-login-alert.sh`: installs the user part (timer and state).
- `post-vpn-logins.py`: compares handshakes with saved state and posts the comment.
- `snapshot-wireguard-handshakes.sh`: root job that writes the handshake snapshot.
- `tests/`: tests for the alert.

## How it works
- Root part: `login-root-jobs.timer`
  (system, 30 s; snapshot job every
  60 s, #1862) runs
  `snapshot-wireguard-handshakes.sh`: `wg show wg0
  latest-handshakes` (public keys and times, no secrets) to
  `/run/wg-handshakes/latest`, mode 0640, readable by GROUP only.
  No sudo rule: your user only reads one file.
- User part: `login-alerts.timer`
  (1 min, shared with SSH alert, #1862) runs
  `post-vpn-logins.py`: compares with saved state, posts ONE
  comment per run, moves the state only after a good post.
  With `SAY` set (the unit sets it to tools/secretary) the
  comment goes through the secretary outbox, so the todo app's
  Updates bell shows it (#169). `SAY=` (empty) posts directly
  with `gh api`.
- Names: `~/.config/claude-setup/vpn-peer-names`, lines
  `PUBLIC_KEY NAME`. Unknown keys show their first 8 chars.

## First time
Root part (any sudo user; the root installer of the SSH alert
installs the folded root timer and the snapshot script, and sets
GROUP to the user's group, #1862):

    cd ~/claude-setup
    cd modules/monitoring
    cd ssh-login-alert
    I=install-sshd-accepted-copy.sh
    sudo sh $I YOURUSER

User part (same folder):

    R=OWNER/PRIVATE-REPO
    sh install-vpn-login-alert.sh $R

## Check it worked
    ls -l /run/wg-handshakes/latest
    J="journalctl --user"
    $J -u login-alerts -n 5

## Undo
    S="systemctl --user"
    T=login-alerts.timer
    $S disable --now $T
    T=login-root-jobs.timer
    sudo systemctl disable --now $T
Then remove the unit files and the script. (This stops the SSH
alert too: the timers are shared.)

## Tests
    bash tests/test_vpn_login_alert.sh

Unreadable state (#1095): an empty or broken state file no longer stops the alert. It is kept as `vpn-login-state.json.bad`, the state is rebuilt from the file's modification time, and one comment says "VPN state was unreadable; rebuilt". Logins after that time still post. Saves are atomic, so a full disk keeps the old file.

Master log (#2926): each login the script posts also writes one master-log line (part `login`, kind `login.vpn`, level 1, subject = the peer label from the names file, or `unnamed-peer`; never a key or IP). A failed post writes `login.post_failed` (level 1). Best effort: a missing `tools/master-log` changes nothing, not even the exit code. Test: `bash tests/test_vpn_login_master_log.sh`.
