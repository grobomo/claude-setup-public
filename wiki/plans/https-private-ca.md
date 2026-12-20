# Plan: HTTPS for the todo app via a private CA (#183)
<!-- Index: HTTPS via a private CA (#183) || agreed; root key on the phone (0046) -->

Status: building: step 8 (phone test by the user) left; steps 1-7 and 9 built 2026-12-12 (#183). Design agreed on #183 (option B: private CA, intermediate on the server, name constraint). Root key location: made and kept in iSH on the phone ([decision 0046](../decisions/0046-root-key-on-phone.md)).

## Goal

The phone opens the todo app over `https://` on the VPN address, with no warning, after installing one profile (the root cert). Secure-context browser features (clipboard, install as app, push) then work.

## Design

- Root CA: EC P-256 key made in iSH on the phone (decision 0046), encrypted with a passphrase only the user knows. It never touches the server. Valid 10 years. Used about once a year to sign an intermediate. Its cert is the only thing the phone installs.
- Name constraints on the root (critical), covering EVERY name type a server cert may use:
  - DNS: `.internal` only (a TLD reserved for private use by ICANN, 2024; to verify before build).
  - IP: the VPN subnet only.
- Why both: RFC 5280 4.2.1.10, "Restrictions apply only when the specified name form is present". A root limited to IPs alone could still sign any DNS name, for example a bank's.
- Intermediate CA: key on the server (mode 600), valid 1 year, pathlen 0 (it cannot make more CAs). Signs server certs. Losing it: issue a new one; the phone does not change (#183 comment, RFC 5280 6.1).
- Server cert: 30 days, renewed by a timer at 20 days. SAN = the VPN IP (+ an optional `.internal` name). EKU serverAuth. Meets Apple's rules (support.apple.com/en-us/103769): SHA-2, name in SAN, EKU, at most 825 days.
- TLS in the app: Python `ssl` in serve-comms-app.py (no proxy, no new daemon). Port 8443; port 8080 stays for one transition week, then redirects.

## Tools

- `openssl` CLI from AlmaLinux baseos (3.5.10). Not installed today (only the library); distro package, so install + log. Correction for #183: an earlier comment said it was installed.
- Python `ssl` (stdlib) for serving.

## Steps

1. Install openssl (changelog, dependencies index).
2. Server: `make-intermediate-request.sh` makes the intermediate key (mode 600) and a signing request (CSR), and prints it.
3. Phone (iSH, user): `make-root-and-sign.sh` (short commands, 38 columns) makes the root key + cert once, signs the pasted CSR with the constraints and pathlen 0, prints the intermediate cert and the root cert. The user pastes both back on the issue (both are public; the root KEY stays on the phone).
4. Server: `install-intermediate.sh` checks the pasted intermediate against the CSR key and the root, then builds the `.mobileconfig` profile from the root cert.
5. `renew-server-cert.sh` + timer (20-day renewal).
6. App: `TLS_CERT`/`TLS_KEY` env -> serve HTTPS when set.
7. Tests: chain verifies; a cert for `example.com` signed by the intermediate is REJECTED by `openssl verify` (name constraint proof); expired cert rejected; app serves TLS in a test.
8. Phone test by the user: install profile, turn on full trust, open the https URL, no warning. Then try the bad cert: must fail.
9. README + howto; wiki index.

## Decided
- Root key location: iSH on the phone (decision 0046, the user on #183).
- Port 8080: kept for one week next to 8443, then it redirects to https. My call (the user put me in charge of approach): a week lets a stale bookmark still work while the user moves.
- To verify before step 3: iSH installs openssl with `apk add openssl` (from memory; check the Alpine package index).

## Phases

Everything but the phone test is built. Step 8 (phone test) is left out: it needs the user.

1. Install openssl (built: #183)
2. make-intermediate-request.sh (built: #183)
3. make-root-and-sign.sh for iSH (built: #183)
4. install-intermediate.sh and profile (built: #183)
5. renew-server-cert.sh and timer (built: #183)
6. App serves HTTPS with TLS_CERT/TLS_KEY (built: #183)
7. Tests: chain, name constraint, expiry, TLS (built: #183)
8. README, howto, wiki index (built: #183)
