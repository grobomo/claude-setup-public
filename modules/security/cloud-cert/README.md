# cloud-cert: shared cert lifecycle for cloud credentials (#1359)

One place for the leaf cert and key that AWS, Azure and GCP sessions use (plan `wiki/plans/cloud-credentials.md` phase 0.5, tool choices in decision 0118). Claude must never be able to read the key.

Status: parts 1, 2 and 3 of 4 built (helper user and socket, cert install, expiry alarm). Still to build: signing through the socket. The revoke runbook (part 4) is done: wiki/howto/revoke-cloud-cert.md.

## Parts
- `setup-cloud-cert-helper.sh` (root, via gsu; `--check` for anyone): makes system user `cloud-cert` (nologin), `/etc/cloud-cert` mode 700 owned by it, a root-owned copy of `cloud-cert-helper.py` and the units `cloud-cert-helper.socket` and `.service`. Systemd owns the socket (socket activation, so the daemon never chowns): `/run/cloud-cert/helper.sock`, mode 660, group of the sudo caller. Commands: `ping`, `status` (cert subject and expiry; never the key). `--check` as claude fails if `cat /etc/cloud-cert/leaf.key` works. No env hooks, refuses symlinks.
- `install-cloud-leaf-cert.sh`: run as `install-cloud-leaf-cert.sh CERT KEY [DEST_DIR]`; copies the cert and key into DEST_DIR (default `/etc/cloud-cert`, must exist with mode 700) as `leaf.crt` and `leaf.key`, mode 600. Refuses a symlink, a group or world readable key, a file or dest inside a git work tree, a key that does not match the cert, and an expired cert. Prints the subject and expiry, never the key.
- `check-cloud-cert-expiry.sh`: `check-cloud-cert-expiry.sh [CERT]` (run daily by the folded `security-checks.timer`, #1863): exits 0 when the cert is valid for more than 14 days. Otherwise (under 14 days, expired, unreadable) it adds one P1 card via tools/board and exits 1. A stamp per expiry date stops a new card each day. Set `CLOUD_CERT_READ_CMD` to the helper command once part 1 exists (default `cat`).
- `tests/test_cloud_cert_master_log.sh` (in the repo `tests/`): the expiry check writes master-log lines `cert.expiring` and `cert.check-failed` (level 2); a quiet run writes none (#2983).
- `cloud-cert-helper.py`: the helper daemon (`ping`, `status`); `setup-cloud-cert-helper.sh` installs a root-owned copy of it.
- `tests/`: the tests for the three tools: `install-cloud-leaf-cert.sh`, `check-cloud-cert-expiry.sh` and `cloud-cert-helper.py`.

## First-time steps
1. Run the test (no root, no network, throwaway CA):
```
M=modules/security/cloud-cert
bash $M/tests/test_*.sh
```
Expected last line: `ok: all install-cloud-leaf-cert checks`.
2. Real install (later, after part 1 made the dir): root runs the script with the cert and key paths, then deletes the source key.
