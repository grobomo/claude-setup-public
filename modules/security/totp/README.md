# totp: 2FA approval for boundary changes (#249)

Proves the phone owner said yes to one exact change. A code from an Authenticator app is checked by root-owned tools, so Claude (a normal user) cannot forge it. Plan and reasons: `wiki/plans/totp-approval.md`.

Status: built, tested, installed (part 2); gsu calls it with `gsu-totp` (#1241).

## Parts
- `totp-verify.py`: RFC 6238 check (6 digits, 30 s, window +-1). A code works once. 5 wrong = 15 min lock. `new-secret` makes a secret.
- `approve.py`: `request` (asks, optional push), `confirm` (hidden terminal prompt for the code), `check [--consume]` (exit 0 only for a fresh record of the same text).
- `install-totp-approve.sh`: root install into root-owned dirs; `undo` removes it.
- `tests/`: shell tests for both tools (no root, no network).
- `tests/test_totp_master_log.sh` (repo tests/): `approve.py confirm` writes totp.approved (1), totp.refused (2), totp.failed (2) to the master log, never the code or secret (#2984).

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
- gsu calls it through `$ gsu-totp TEXT` (#1241). security-guard does not call `check` yet.

## What the code prompt means
In a gsu plan, a line `$ gsu-totp TEXT` stops the run at a prompt on the root terminal: "Code for the request above:". The box above it shows the step number and TEXT. Type the 6-digit code from the Authenticator app (nothing shows as you type) and press Enter.
- Typing the code says yes to exactly that TEXT in exactly this run. It cannot be reused for another run or step.
- Wrong code, no code (Enter or Ctrl-D), or 5 wrong codes (15 min lock): the run stops before the next step, nothing after it runs, and the audit says "TOTP refused".
- "TOTP not installed": `/etc/claude-approve/secret` or the tools are missing. gsu refuses (fails closed); the part 2 install must run first.
- A code works once. If a step failed and you retry, wait for the next 30-second code.
- If you did not expect the prompt, type nothing: press Ctrl-C and tell Claude. Never type the code into chat or a GitHub comment.

Which plans need it: the plan checker (`totp_unguarded` in `claude-sudo-window.sh`, patterns in `TOTP_TRIGGERS`, one place) refuses a plan at `gsu` time when a step line mentions sudoers, the TOTP secret, authorized_keys, secrets files, or publishing (git push, gh pr merge, npm publish, ...) and no `gsu-totp` line comes before it (a `$ sudo` line only needs one anywhere, since it runs last). Limit: a script pinned with `gsu-file` is not read, so the plan author must still add the line.

First live run (pairing test): a plan with only `$ gsu-totp pairing test`.
