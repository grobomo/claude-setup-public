# monitoring/vpn-login-alert

A post on one issue in a PRIVATE GitHub repo when a WireGuard (VPN)
peer connects: its first handshake ever, or one after more than 1 h
without any. Alerts arrive within about 1 min. Plan and why:
wiki/plans/vpn-login-alert.md (#169).

WireGuard keeps no connect log, so a "login" is a handshake. A
phone that is on the VPN but idle for over 1 h (no traffic, no
keepalive) also counts as "back" when it next sends something.

## How it works
- Root part: `wg-handshakes-snapshot.timer` (system, 1 min) runs
  `snapshot-wireguard-handshakes.sh`: `wg show wg0
  latest-handshakes` (public keys and times, no secrets) to
  `/run/wg-handshakes/latest`, mode 0640, readable by GROUP only.
  No sudo rule: your user only reads one file.
- User part: `post-vpn-logins.timer` (1 min) runs
  `post-vpn-logins.py`: compares with saved state, posts ONE
  comment per run, moves the state only after a good post.
  With `SAY` set (the unit sets it to tools/secretary) the
  comment goes through the secretary outbox, so the todo app's
  Updates bell shows it (#169). `SAY=` (empty) posts directly
  with `gh api`.
- Names: `~/.config/claude-setup/vpn-peer-names`, lines
  `PUBLIC_KEY NAME`. Unknown keys show their first 8 chars.

## First time
Root part (any sudo user; GROUP = your
user's group). Short names first:

    cd ~/claude-setup
    cd modules/monitoring
    cd vpn-login-alert
    S=snapshot-wireguard-handshakes.sh
    L=/usr/local/libexec
    U=wg-handshakes-snapshot
    D=/etc/systemd/system
    sudo install -Dm755 $S $L/$S
    sudo install -m644 $U.* $D/
    sudo systemctl edit $U.service

In the editor add `[Service]` and `Environment=GROUP=YOURGROUP`.

    C="sudo systemctl"
    $C enable --now $U.timer

User part (same folder):

    R=OWNER/PRIVATE-REPO
    sh install-vpn-login-alert.sh $R

## Check it worked
    ls -l /run/wg-handshakes/latest
    J="journalctl --user"
    $J -u post-vpn-logins -n 5

## Undo
    U=wg-handshakes-snapshot
    P=post-vpn-logins
    C="systemctl --user"
    $C disable --now $P.timer
    C="sudo systemctl"
    $C disable --now $U.timer
Then remove the unit files and the script.

## Tests
    bash tests/test_vpn_login_alert.sh

Unreadable state (#1095): an empty or broken state file no longer stops the alert. It is kept as `vpn-login-state.json.bad`, the state is rebuilt from the file's modification time, and one comment says "VPN state was unreadable; rebuilt". Logins after that time still post. Saves are atomic, so a full disk keeps the old file.
