# Plan: 2FA (TOTP) approval for security-boundary changes (#249)
<!-- Index: 2FA (TOTP) approval (#249) || root-owned verifier, push, draft; part 1 built -->

Status: part 2 installed (gsu run 20261217-191846, files match the pinned hashes). Opens 1 and 2 decided in [decision 0111](../decisions/0111-totp-code-at-gsu-terminal.md). Part 5 (gsu-totp plan line, #1241) is built; next: the user's pairing test (plan with only `gsu-totp "pairing test"`). Module README: `modules/security/totp/README.md`.

## Why
Today every comment on the comms issues is posted by one GitHub account through Claude's own token, so nothing can tell the user's "yes" from Claude's (security-guard.md, item 3). A TOTP code is something only the user's phone can make, so a root-owned check of it is real proof of approval.

## Design
```
Claude asks -> root tool "approve"
  (request id, text, sha256 of change)
approve -> push to phone:
  "Approve TEXT? id"
user -> types 6-digit code on a
  channel Claude cannot read (Open 2)
totp-verify -> root, root-owned
  secret + state; ok -> writes a
  signed-off record
```
Parts:
1. `modules/security/totp/totp-verify.py` (DONE, this PR): RFC 6238 check, window +-1 step, a code works once (state keeps last counter), 5 wrong = 15 min lock, secret must be root-owned mode 600, fail closed. Stdlib only, no new dependency.
2. Root-owned install: secret created by `new-secret` and shown ONCE to the user (gsu-run-private), scanned into the Authenticator app; files `/etc/claude-approve/secret` and `/var/lib/claude-approve/state`, both root, 600. (SCRIPT DONE, NOT RUN: `modules/security/totp/install-totp-approve.sh`, sudo plan below; running it needs the user's yes.)
3. (DONE, `modules/security/totp/approve.py`: `request`, `confirm` with a hidden terminal prompt, `check [--consume]`; record `ID.ok` binds sha256 of the text, valid 10 min, one use; dir must be root-owned and not group/other-writable; lesson 249-approval-record-lifecycle) `approve` request tool + the signed-off record (id, text hash, time). Guard and sudo-window read the record; no record = no boundary change.
4. Push notification to the phone. (DONE as a channel-agnostic hook: `request` runs the command in `/etc/claude-approve/notify`, message on stdin, root-owned file only, best-effort. ntfy = `curl -s --data-binary @- URL`. Nothing is configured, so no push is sent until the user picks a channel, Open 1.)

## Decisions for the user
- Code entry: the code must NOT go into chat or a GitHub comment. Claude reads those and could use the code first (replay protection only stops a second use). It must go straight to a root-owned prompt.
- Bind the code to one request: the phone shows the request text and id, so a code cannot be reused for a different change.
- Push options (community/vendor info, not tested here):
  - ntfy app (iOS app store). Self-hosted needs `upstream-base-url` to ntfy.sh for instant iOS delivery; the message text stays on the server, only a poll id goes upstream (docs: https://docs.ntfy.sh/config/ and https://docs.ntfy.sh/known-issues/).
  - Own Safari web push: only for a Home Screen web app, iOS 16.4+, permission asked after a tap (https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/). More code to own (VAPID keys, service worker); forum reports of flaky iOS background delivery (not official).
  - Suggestion: ntfy first (less to build), web push later if wanted. The card asked for web push, so this is the user's call.
- Reddit could not be checked (blocked). Existing projects: many TOTP libraries (Go, JS, Rust, passlib for Python); none checked against rule 6, since the verifier is ~100 lines of stdlib. Practitioner notes agree on: window +-1, replay keyed on the counter, rate limit outside the algorithm (https://oneuptime.com/blog/post/2026-08-29-how-to-block-reuse-of-a-totp-code-during-its-30-second-validity-window/view).

## Open
1. Push: ntfy or web push?
2. Where to type the code: terminal prompt (like gsu-ask) or a root-owned web form on the VPN?
3. Secret backup: a second device or paper backup of the secret (else a lost phone locks boundary changes).
4. Clock: the server time must be right (chrony); verifier trusts the local clock.

## Part 2 sudo plan (NOT RUN, needs the user's yes)
Run from an up-to-date main checkout after this is merged. Fill each SHA with `sha256sum FILE`; PATH placeholders as in plan 279.

```
$ F=$GSU_FILES
$ I=PATH/install-totp-approve.sh
$ gsu-file inst SHA $I
$ gsu-file tv SHA PATH/totp-verify.py
$ gsu-file ap SHA PATH/approve.py
$ A="$F/inst $F/tv $F/ap"
$ gsu-run-private sh $A
$ gsu-pause Add the secret in the app
```

- gsu-run-private: the secret is shown to the user only, never saved to run.log, so Claude never sees it.
- Google Authenticator: "+" -> "Enter a setup key" -> paste the secret, "Time based" (a QR code needs a second screen; the phone is the only screen).
- Re-run = update the tools, the secret is kept and not shown. Rotate: `undo`, then install again (pair the app again).
- Check after: `sudo stat -c '%U %a' /etc/claude-approve/secret` prints `root 600`.
- Undo: `$ gsu-run sh $GSU_FILES/inst undo`.
- Note for the wiring step: the record dir is root 700, so a user-level reader (the security-guard timer) cannot read records; only root (gsu, sudo-window) can run `approve check`.

## Tests and undo
Part 1 test: `bash modules/security/totp/tests/test_totp_verify.sh` (RFC 6238 vectors, window, replay, lockout, file checks). Mutations checked: replay check removed, lock removed, mode check removed. Undo of part 1: delete the folder (nothing runs it). Later parts: remove the two root dirs and the tool.

## Not in this PR
Part 2 (root install), part 4 (push), wiring the guard and sudo-window to `approve check`, and the Authenticator pairing. Split: done = installer (#249 part 2 script). Next: the user runs the part 2 sudo plan; then sudo-window calls `check --consume` (protected path: the user reviews); then push (needs Open 1).
