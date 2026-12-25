# private-ca

HTTPS for apps on the VPN with your own certificate authority.
Plan and reasons: [wiki/plans/https-private-ca.md](../../../wiki/plans/https-private-ca.md) (#183).

Three layers, each limited:

- **Root CA**: made and kept on your phone (iSH), passphrase-locked, 10 years. Its name constraints mean it can only vouch for `.internal` names and your VPN subnet, so even if stolen it cannot fake any public website.
- **Intermediate CA**: key on the server (mode 600), 1 year, may not make further CAs (pathlen 0).
- **Server cert**: 30 days, renewed every 20 days by a timer.

## Parts

- `make-intermediate-request.sh`: server; makes the intermediate key (mode 600) and prints the signing request.
- `make-root-and-sign.sh`: phone (iSH); makes the root CA on first run and signs the request.
- `install-intermediate.sh`: server; checks the signed certificates and installs them.
- `renew-server-cert.sh`: makes the 30-day server cert for the VPN address.
- No unit of its own: the security-checks job `renew-server-cert` (every 20 days) runs `renew-server-cert.sh` (#1948, #2520).
- `make-phone-profile.py`: writes the `.mobileconfig` that installs the root on the phone.
- `tests/`: `test-private-ca.sh` (see Tests).

## First-time steps

Needs the `openssl` command on the server (`dnf install openssl`) and in iSH (`apk add openssl`).

1. Server: `sh make-intermediate-request.sh` prints a signing request.
2. Phone (iSH): save it as `int.csr`, then `sh make-root-and-sign.sh SUBNET MASK < int.csr`. The first run asks for a new root passphrase. It prints two certificates.
3. Server: save that output as `paste.pem`, then `sh install-intermediate.sh paste.pem`. It checks the certificates belong to your key and that the root carries both name constraints.
4. Server: `sh renew-server-cert.sh VPN_IP` makes the server cert.
5. Server: `python3 make-phone-profile.py ~/.config/claude-setup/tls/root.crt > private-ca.mobileconfig`, open it on the phone, install it, then turn on full trust under Settings > General > About > Certificate Trust Settings.
6. Start the app with `TLS_CERT=.../server.crt TLS_KEY=.../server.key`; it then also listens on `TLS_PORT` (default 8443).

## Tests

`sh tests/test-private-ca.sh` (needs openssl; uses temp dirs and documentation IPs). Checks include: a cert for `example.com` signed by the intermediate is rejected, an IP outside the subnet is rejected, and a certificate for someone else's key is refused at install.

- `bash tests/test_private_ca_master_log.sh` (fake openssl, temp master-log dir): a good renewal writes one `ca.renewed` line, a failed one writes `ca.renew-failed`, a usage error writes none, and a missing writer leaves the exit code alone.

## Gotcha

Server certs carry no CN (common name). OpenSSL checks a CN against the DNS name constraint, and a bare-IP CN fails it.
