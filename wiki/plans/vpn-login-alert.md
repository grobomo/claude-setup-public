# Plan: VPN login alert, 1 min (#169)
<!-- Index: VPN login alert, 1 min (#169) || built, needs a sudo install -->

Status: done 2026-12-12 (#169): `modules/monitoring/vpn-login-alert/` has the snapshot script, poster, both timers and tests; the root snapshot timer is live. Posting now goes via the secretary outbox.

Ask (user, #169): "Yes build the 1 min alert". Same pattern as the SSH alert (modules/monitoring/ssh-login-alert).

## Facts
- WireGuard writes no connect log; tools infer "connected" from each peer's last handshake time (`wg show IF latest-handshakes`). Examples: [jbaiter gist](https://gist.github.com/jbaiter/b9e1c5bce9567531e14a4be474c0e203), [wireguard-client-connection-notification](https://github.com/alfiosalanitri/wireguard-client-connection-notification), [wg-monitor](https://www.github.com/zorael/wg-monitor). Reddit (quarantined summary, r/WireGuard): nothing on topic.
- `wg show` needs root (netlink admin).
- The sudo-window audit lists every sudo line logged during a window and alerts on any not in the plan (claude-sudo-window.sh, audit()). A NOPASSWD rule run every minute would land in every window audit as "NOT IN THE PLAN".

## Design (changed from the approved sudo rule, see Why)
1. Root side, tiny: a system timer (1 min) runs `snapshot-wireguard-handshakes.sh`, which writes the `latest-handshakes` output (public keys + times only) to `/run/wg-handshakes/latest`, mode 0640, group set in the unit. No sudo rights change.
2. User side: a user timer (1 min) runs `post-vpn-logins.py`. It reads the snapshot, compares with its saved state, and posts ONE comment per run on the alert issue when a peer:
   - handshakes for the first time, or
   - handshakes after more than 1 h without one (VPN_AWAY_SEC).
3. Names: `~/.config/claude-setup/vpn-peer-names` (KEY NAME lines, private). Unknown key: first 8 chars.
4. State moves only after a successful post (GitHub down: late, never lost). First run: baseline, no flood.
5. Stale snapshot (older than 5 min): one warning line in the journal, exit 3, no post.

## Why not the sudo rule
It works, but it would make every sudo-window audit raise a false alert, and it widens Claude's sudo rights. The root timer gives Claude read access to one file and nothing else.

## Tests
Fake snapshot + fake gh: first run baseline; new peer; back after 2 h; back after 10 min (no post); two peers one comment; GitHub down keeps state; stale snapshot; no config. Snapshot script with a fake wg: atomic write, mode, failure keeps the old file. Mutants: drop the away check, move state before the post, skip the stale check.

## Install
Root part through a gsu plan (pinned files, `systemd-analyze verify`, start, show the file). User part: install script, like the SSH alert.

## Undo
`systemctl disable --now wg-handshakes-snapshot.timer`, remove the two units and the script; user timer: `systemctl --user disable --now post-vpn-logins.timer`.
