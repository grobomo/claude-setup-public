<!-- Index: modules/security README || what each security part does, first steps, tests (#2372) -->
# Security

Parts that keep Claude from changing the server or reading secrets on its own. Each directory has its own README with the details.

## Parts

- `cloud-cert/`: lifecycle of the shared cloud leaf cert and key: a helper user and socket, a cert installer, a daily expiry check. Claude must never read the key. Setup is root (gsu) work.
- `totp/`: 2FA approval for boundary changes. `totp-verify.py` checks the code, `approve.py` asks and records the approval, `install-totp-approve.sh` installs them root-owned. Called by `gsu-totp`.

## First-time steps

1. Read the README in the directory you want.
2. Both parts install as root, so a manager runs the install step; a worker only runs the tests.
3. After install, run the part's check (`--check` for `cloud-cert/`, a test approval for `totp/`).

## Tests

Each part keeps its tests in its own `tests/` directory. Run one directly, for example:

    bash modules/security/totp/tests/test_totp_verify.sh

All of them run with `tools/run-local-tests`. The test `tests/test_hardening_security_readme.sh` checks that this README names every directory above.
