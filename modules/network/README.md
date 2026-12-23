<!-- Index: modules/network README || what each network part does, how to run its tests (#2373) -->
# Network

VPN and private HTTPS for the server. Each part has its own README with the steps.

## Parts

- `wireguard/`: WireGuard VPN for phones, one key per person. `setup-wireguard-server.sh` sets up the server, `manage-wireguard-peers.sh` adds and removes people. Run by the user with sudo. Tests: `test_setup_wireguard_server.sh`, `test_manage_wireguard_peers.sh`. See [wireguard/README.md](wireguard/README.md).
- `private-ca/`: your own certificate authority, so apps on the VPN get HTTPS. Scripts make the root and intermediate CA and the phone profile; a timer renews the server cert. Run by the user, the timer by systemd. Scripts: `make-root-and-sign.sh`, `make-intermediate-request.sh`, `install-intermediate.sh`, `make-phone-profile.py`, `renew-server-cert.sh`. Units: `renew-server-cert.service`, `renew-server-cert.timer`. Test: `test-private-ca.sh`. See [private-ca/README.md](private-ca/README.md).

## First steps

```
cd modules/network/wireguard/tests
bash test_setup_wireguard_server.sh
cd ../../private-ca/tests
bash test-private-ca.sh
```

The tests change nothing on the server. Then follow the steps below.

## First-time steps

1. Set up the VPN first: follow `wireguard/README.md` ("First phone").
2. Then HTTPS: follow `private-ca/README.md` ("First-time steps").

## Run the tests

    cd modules/network/wireguard/tests
    for t in test_*; do bash $t; done
    cd ../../private-ca/tests
    bash test-private-ca.sh
    cd ../../../../tests
    bash test_network_system_readme.sh

Or run them all with `tools/run-local-tests`.
