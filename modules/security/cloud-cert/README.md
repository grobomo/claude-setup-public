# cloud-cert: shared cert lifecycle for cloud credentials (#1359)

One place for the leaf cert and key that AWS, Azure and GCP sessions use (plan `wiki/plans/cloud-credentials.md` phase 0.5, tool choices in decision 0118). Claude must never be able to read the key.

Status: part 2 of 4 built (cert install). Still to build: the helper user and socket (part 1), the expiry alarm (part 3), the revoke runbook (part 4).

## Parts
- `install-cloud-leaf-cert.sh CERT KEY [DEST_DIR]`: copies the cert and key into DEST_DIR (default `/etc/cloud-cert`, must exist with mode 700) as `leaf.crt` and `leaf.key`, mode 600. Refuses a symlink, a group or world readable key, a file or dest inside a git work tree, a key that does not match the cert, and an expired cert. Prints the subject and expiry, never the key.

## First-time steps
1. Run the test (no root, no network, throwaway CA):
```
bash modules/security/cloud-cert/tests/test_install_cloud_leaf_cert.sh
```
Expected last line: `ok: all install-cloud-leaf-cert checks`.
2. Real install (later, after part 1 made the dir): root runs the script with the cert and key paths, then deletes the source key.
