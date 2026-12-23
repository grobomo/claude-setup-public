<!-- Index: modules/network README || what each network part does, how to run its tests (#2373) -->
# Network

VPN and private HTTPS for the server. Each part has its own README with the steps.

## Parts

- `wireguard/`: WireGuard VPN for phones, one key per person. `setup-wireguard-server.sh` sets up the server, `manage-wireguard-peers.sh` adds and removes people. Run by the user with sudo. See [wireguard/README.md](wireguard/README.md).
- `private-ca/`: your own certificate authority, so apps on the VPN get HTTPS. Scripts make the root and intermediate CA and the phone profile; a timer renews the server cert. Run by the user, the timer by systemd. See [private-ca/README.md](private-ca/README.md).

## First-time steps

1. Set up the VPN first: follow `wireguard/README.md` ("First phone").
2. Then HTTPS: follow `private-ca/README.md` ("First-time steps").

## Run the tests

    bash modules/network/wireguard/tests/test_setup_wireguard_server.sh
    bash modules/network/wireguard/tests/test_manage_wireguard_peers.sh
    bash modules/network/private-ca/tests/test-private-ca.sh
    bash tests/test_network_system_readme.sh   # this README names every part

Or run them all with `tools/run-local-tests`.
