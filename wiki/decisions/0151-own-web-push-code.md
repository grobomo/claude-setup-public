# 0151: Web Push on own code over python3-cryptography, not pywebpush (#1730)
<!-- Index: 0151 Web Push on own code, not pywebpush -->
Topics: comms-app

Status: proposed (worker claude6; the manager accepts or supersedes)

## Context
Decision 0150 chose Web Push for two deadline events. Global rules 6 and 7 ask for a comparison before a push library is added.

## Options
- (a) pywebpush (needs py-vapid, http-ece, requests; none is an AlmaLinux package; pip install from PyPI).
- (b) About 60 lines of own code in `modules/comms-app/deadline_push.py` on python3-cryptography (RFC 8291 aes128gcm, RFC 8292 VAPID), stdlib urllib for the POST.

## Choice
(b).

## Why
- python3-cryptography is a distro package with gpgcheck and is already on the server as an ansible-core dependency (wiki/inventory/dependencies.md). (a) adds four PyPI packages to review, pin and hash (rule 6).
- The need is small: one payload type, one key, two events. The own code is read against the RFCs and tested by a second, independent decrypt in the test.
- Limit: python3-cryptography is not installed on every dev host, so the crypto round-trip test skips there (the logic and route tests still run).
- Rule 7: no Reddit query made; the choice follows from the package source (rule 6), not from opinion.

Sources: RFC 8291 (Message Encryption for Web Push), RFC 8292 (VAPID), #1730, decision 0150.
