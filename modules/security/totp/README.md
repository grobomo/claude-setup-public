# totp: 2FA approval for boundary changes (#249)

Proves the phone owner said yes to one exact change. A code from an Authenticator app is checked by root-owned tools, so Claude (a normal user) cannot forge it. Plan and reasons: `wiki/plans/totp-approval.md`.

Status: built and tested, NOT installed. Installing adds a root secret and needs the user's yes (sudo plan in the wiki plan, part 2).

## Parts
- `totp-verify.py`: RFC 6238 check (6 digits, 30 s, window +-1). A code works once. 5 wrong = 15 min lock. `new-secret` makes a secret.
- `approve.py`: `request` (asks, optional push), `confirm` (hidden terminal prompt for the code), `check [--consume]` (exit 0 only for a fresh record of the same text).
- `install-totp-approve.sh`: root install into root-owned dirs; `undo` removes it.

## First-time steps
1. Run the tests (no root, no network):
```
T=modules/security/totp/tests
for t in $T/*.sh; do bash $t|tail -1
done
```
2. The user approves the sudo plan; root runs the installer (secret shown once, never logged).
3. Add the secret to the app: "Enter a setup key", "Time based".
4. Try it as root:
```
D=/usr/local/libexec/claude-approve
A=$D/approve.py
$A request --id t1 --text "test"
$A confirm --id t1
$A check --id t1 --text "test"
```

## Gotchas
- The code is typed at the root prompt, never in chat or a GitHub comment: Claude could read it and use it first.
- A record lasts 10 min and works once with `--consume`.
- Server clock must be right (chrony).
- Push: put a command in `/etc/claude-approve/notify` (root-owned); the message arrives on stdin. Nothing is set, so no push is sent.
- Not wired yet: sudo-window and security-guard do not call `check` (protected path; the user reviews).
