# network/wireguard

WireGuard VPN for phones (#75, decision 0031), one key per person (#169).

## First phone

    S=setup-wireguard-server.sh
    sudo sh $S PHONE_PUBLIC_KEY

The phone makes its key in the WireGuard app; post only the PUBLIC key. The script prints the server public key for the app. A re-run keeps every other person's key.

## More people

    M=manage-wireguard-peers.sh
    sudo sh $M add NAME KEY
    sudo sh $M list
    sudo sh $M remove NAME

- `add`: next free address (.3 and up; .2 is the first phone), applied live, no restart. Prints the settings for that person's app.
- `remove`: cuts the key off at once (lost or hacked phone). To replace a key: `remove`, then `add` with the new one.
- `list`: name, address, last seen.
- Everyone lands in the same firewall zone: the web app and DNS only, no SSH. IP forwarding is off, so phones cannot reach each other.

Plan: [wireguard-key-per-person](../../../wiki/plans/wireguard-key-per-person.md).

## Tests

`tests/test_setup_wireguard_server.sh` and `tests/test_manage_wireguard_peers.sh` (fake `wg`, no root; CI and `tools/ship`).
