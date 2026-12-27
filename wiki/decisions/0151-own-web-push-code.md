# 0151: Web Push on own code over python3-cryptography, not pywebpush (#1730)
<!-- Index: 0151 Web Push on own code, not pywebpush -->
Topics: comms-app

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, modules/comms-app/deadline_push.py:22); was proposed (worker claude6; the manager accepts or supersedes)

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
- Rule 7: the Reddit query could not run on the fix host (see Community opinion); the choice follows from the package source (rule 6) and the web search.

## Community opinion
- Reddit: `tools/reddit search Python "pywebpush web push"` failed on the host (the reddit-reader venv is missing), so no Reddit opinion was read. Re-run it where the tool works.
- Web search "python web push github": [pywebpush](https://github.com/web-push-libs/pywebpush) (web-push-libs) is the library people point to; it does encryption and VAPID in one `webpush()` call. Other results are small: [solidwebpush](https://www.github.com/sergioburdisso/solidwebpush), [pushpad-python](https://github.com/pushpad/pushpad-python) (a paid service) and an older fork [mohawk2/pywebpush](https://github.com/mohawk2/pywebpush).
- Reading: the community default is pywebpush. We still choose own code on python3-cryptography for fewer PyPI packages to pin and review (rule 6); revisit if the Web Push needs grow (more payload types, Windows header quirks).

Sources: RFC 8291 (Message Encryption for Web Push), RFC 8292 (VAPID), #1730, decision 0150.
