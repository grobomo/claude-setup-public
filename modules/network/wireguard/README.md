# network/wireguard

WireGuard VPN for one phone (#75, decision 0031).

    sudo sh setup-wireguard-server.sh PHONE_PUBLIC_KEY

The phone makes its key in the WireGuard app; post only the PUBLIC key.
The script prints the server public key for the app. Tests:
`tests/test_setup_wireguard_server.sh` (fakes; CI).
