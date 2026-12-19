# Plan: a WireGuard key for user2 (#169)
<!-- Index: A WireGuard key per person (#169) || built, waiting on the key -->

Status: done 2026-12-12 (#169): `manage-wireguard-peers.sh` and the setup re-run fix are on main with tests. The sudo plan run on #169 is the user's and is not checked here.
Built 2026-12-11: manage-wireguard-peers.sh + setup keeps peers; tests 26/26, 12/12 mutants caught. Next: user runs the sudo plan on #169.

## Goal
user2's phone reaches the todo app over its own WireGuard key. The user can cut that key off in one command without touching their own.

## Build
- New `modules/network/wireguard/manage-wireguard-peers.sh` (root): `add NAME PUBLIC_KEY`, `remove NAME`, `list`.
  - add: next free address (.3 and up), writes a named `[Peer]` block to wg0.conf and applies it live with `wg set wg0 peer KEY allowed-ips IP/32` -- no restart, so the user's own tunnel never drops ([wg(8)](https://man7.org/linux/man-pages/man8/wg.8.html)).
  - remove: `wg set wg0 peer KEY remove` (live, instant) and deletes the block.
  - list: name, address, last seen (`wg show wg0 latest-handshakes`).
- Fix `setup-wireguard-server.sh`: a re-run keeps every peer except "phone" (today it rewrites the file with one peer).
- The phone makes its own key; only the public key travels. No private key ever exists on the server.

## Failure conditions
- Phone lost / hacked: `remove user2`: live at once
- Key leaked: same; new key -> `add` again
- Setup re-run: keeps peers (fix + test)
- Duplicate name/key/IP: add refuses
- Bad config breaks wg0 for the user too: applied live with `wg set`, file checked with `wg-quick strip` first; on error nothing changes
- user2 reaches more than the app: firewall zone wg-phone allows only the app port + DNS (no SSH over VPN)
- user2 reaches the user's phone: IP forwarding is off (checked: /proc/sys/net/ipv4/ip_forward = 0)
- Who did what: each key has its own address; later: the app logs the name per action (new card)
- User away, must revoke fast: one command, spelled out on #169, works from SSH on the phone

## Test
Container tests with fake `wg` (same style as the setup script test): add, duplicate refused, remove, setup re-run keeps peers. Mutation test each.

## Undo
`remove user2`; delete the script. Nothing else changes.
