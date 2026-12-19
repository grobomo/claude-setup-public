# Plan: second login step for the todo app, even on the VPN (#261)
<!-- Index: Todo app second login step (#261) || TOTP login on the VPN, plan only, draft -->

Status: building: step 1 done 2026-12-14 (#261: gate, session store, tests; OFF unless LOGIN_SECRET_FILE is set); step 2 left (built: #1127); step 3 is the user setup (new-secret, scan, first login). Decisions 1-5 below still need the user. Audited 2026-12-16. Card text (#238, user1): add a second auth step before allowing access to the todo app, even on the VPN.

## Why
Today anyone who can reach the app's VPN address is in. One stolen or shared VPN key (or a phone left unlocked) opens everything, including posting comments as the user. A code from the Authenticator app is something only that phone can make.

## Design
```
open app -> no session cookie?
  -> /login page (6-digit code)
code ok -> random session token,
  cookie (HttpOnly, Secure,
  SameSite=Strict), kept hashed
  on the server
every GET/POST -> cookie valid?
  else 401 / redirect to /login
```
- Reuse `modules/security/totp/totp-verify.py` (#249, RFC 6238, replay block, lockout). The app calls it as a subprocess with the code on stdin (never argv), like the app already does for `gh`. No new dependency.
- Separate secret and state from the approval secret of #249. Why: the approval secret must be root-owned so Claude cannot read it. The login secret has to be readable by the app's user, so Claude could read it. Sharing one secret would hand Claude the approval proof. The login step guards against a stranger on the VPN, not against Claude; say so in the README.
- Login files: `~/.config/claude-setup/login-secret` (mode 600) and a state file; run with `--no-owner-check`. Secret made once by `totp-verify.py new-secret`, scanned by the user.
- Session: 32 random bytes (`secrets.token_urlsafe`), only the SHA-256 kept (file in the state dir, mode 600, so a restart does not log the user out). Idle timeout 30 days, hard cap 90 days, "log out" button and a "log out everywhere" that deletes the file. Long on purpose: a phone user will not type a code daily; the user can shorten it.
- Cookie flags per OWASP ASVS 3.4 and MDN: Secure, HttpOnly, SameSite (OWASP's strictest example is `__Host-` prefix + Strict). Secure needs HTTPS: so this ships after #183 (TLS); on plain http the cookie would be refused by the browser.
- Gate placed once at the top of `do_GET` / `do_POST` in `serve-comms-app.py`, allow-list only: `/login`, `/login.js`, `/api/login`. Everything else (pages, `/app.js`, pictures, wiki) needs the session. Default deny, so a new route is protected without remembering.
- Existing CSRF token and Origin check stay (defence in depth). The audit log (#177) gets one line per login (who = VPN address, ok or refused; never the code).
- Lockout: the verifier's 5 wrong = 15 min lock is global, so a stranger on the VPN can lock the user out (denial of service). Accepted for one user; the user can still wait it out or use the server shell to clear state. Alternative (per-address counters) is more code; not now.

## Research
- Official/standard: OWASP Session Management Cheat Sheet and ASVS V3.4 (cookie flags, timeouts): https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html , https://developer.mozilla.org/en-US/docs/Web/Security/Practical_implementation_guides/Cookies . The exact ASVS timeout figures came back garbled in my search; check the source before fixing numbers.
- Existing projects (rule 7 second search): pyotp (https://github.com/pyauth/pyotp, ~3k stars), mintotp, passlib TOTP. None checked under rule 6. Not needed: our verifier is already written and tested (#249).
- Community opinion (Reddit/Stack Exchange): NOT checked. Reddit is blocked for my tools and my search found no Stack Exchange thread on this. Say so on the card.
- Alternatives considered: (a) a reverse proxy with auth (Authelia, oauth2-proxy): a new daemon plus config on a 451 MiB box, more to vet; (b) HTTP basic auth with a password: one factor only, the phone saves it, so it does not meet "second step"; (c) client TLS certificate: strong, but certificate handling on iOS is awkward and #183 already spends that effort on the server side.

## Decisions for the user
1. Same Authenticator entry for login and approvals, or two entries? Recommend two (separate secrets, see above).
2. Session length: 30 days idle / 90 cap, or shorter?
3. Ship after #183 (needs HTTPS for the Secure cookie). OK?
4. Is another person (user1) logging in too? Then one shared secret (simple) or one per person (audit log can say who)? Recommend per person later, shared now.
5. Lost phone: keep a paper copy of the secret, or accept resetting from the server shell?

## Build steps (each a small PR)
1. `/login` page, gate, session store, logout. Tests with a fake clock: no cookie = 401 on every route in the route table (a test lists all routes, so a new unguarded route fails), wrong code, replay, lockout, expired session, cookie flags, restart keeps session, code never in logs or audit file.
2. Audit-log line + settings "log out" button.
3. User's setup: `new-secret`, scan, first login. No sudo needed.

## Phases (each one worker-ok card, in this order)

1. Gate, session store and tests, off unless `LOGIN_SECRET_FILE` is set (built: #83).
2. Audit-log line for each login, failure and logout, and a "log out" button in settings with a logout route that ends the session. Tests: logout then a request = 401; the audit line holds no code; a test that lists all routes still passes. (built: #1127; the login and failure audit lines already came with #83)

Not in this list: step 3 (the user's `new-secret`, scan and first login) and the decisions for the user above.

## Tests and undo
Mutations to run when built: gate removed from `do_POST`, cookie flag dropped, session never expires. Undo: delete the gate lines and the login files; nothing else depends on them.

## Not in this PR
All code. This PR is the plan only (the card asks for research and a plan).
