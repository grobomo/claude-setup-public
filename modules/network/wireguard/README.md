# network/wireguard

WireGuard VPN for phones (#75, decision 0031), one key per person (#169).

## Parts

- `setup-wireguard-server.sh`: sets up the server and the first phone (see First phone).
- `manage-wireguard-peers.sh`: `add`, `list`, `remove` and `sync-names` for more people.
- `tests/`: two tests with a fake `wg` (see Tests).

## First phone

    S=setup-wireguard-server.sh
    sudo sh $S PHONE_PUBLIC_KEY

The phone makes its key in the WireGuard app; post only the PUBLIC key. The script prints the server public key for the app. A re-run keeps every other person's key.

## More people

    M=manage-wireguard-peers.sh
    sudo sh $M add NAME KEY
    sudo sh $M list
    sudo sh $M remove NAME
    sudo sh $M sync-names

- `add`: next free address (.3 and up; .2 is the first phone), applied live, no restart. Prints one ready-to-type block for that person's WireGuard app, labelled like the app's screens, with the Endpoint (`WG_ENDPOINT`, else the server's outside source address) and the port from `wg0.conf`. When Claude runs it in a gsu run, the plan's `gsu-user-action` ("YOUR TURN") repeats the same block, so nothing has to be looked up (#169).
- `remove`: cuts the key off at once (lost or hacked phone). To replace a key: `remove`, then `add` with the new one.
- `list`: name, address, last seen.
- Names file (#177): `add` and `remove` also write `/etc/claude-setup/wg-people` (`ADDR=NAME` per line, mode 644, no keys; `WG_PEOPLE_FILE` overrides). The todo app reads it to show who did what. If it cannot be written, the peer change still happens, with a warning. `sync-names` rewrites it on its own: run it once after install and after any `WG_NET` change.
- Everyone lands in the same firewall zone: the web app and DNS only, no SSH. IP forwarding is off, so phones cannot reach each other.

Plan: [wireguard-key-per-person](../../../wiki/plans/wireguard-key-per-person.md).

## Tests

`tests/test_setup_wireguard_server.sh` and `tests/test_manage_wireguard_peers.sh` (fake `wg`, no root; CI and `tools/run-local-tests`).
