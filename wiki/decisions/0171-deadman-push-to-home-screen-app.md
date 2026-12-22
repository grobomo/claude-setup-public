# 0171: Deadman push goes to the home-screen app from the VPS; email stays as backup; ntfy removed (#2067)
<!-- Index: 0171 Deadman push: home-screen app from the VPS, email backup, no ntfy (#2067) || accepted, refines 0168 -->
Topics: deploy-and-services security comms-app

Status: accepted 2026-12-22 (manager decision on #2067, part of #1728). Refines 0168: email through Healthchecks is no longer the push, it is the backup. 0168's other choices stay.

## Context
The user wrote on #2046: "I thought we decided not to use ntfy and to push to claude home screen app instead". Earlier, on #1970: "No ntfy app".

The home-screen app push (decision 0150, `modules/comms-app/deadline_push.py`) is sent by the main host, and the deadman fires exactly when the main host is down. But `send_push(sub, payload, pem)` needs only a subscription (from `push-subs.json`) and the VAPID private key: it POSTs to the push service's endpoint (RFC 8030), so the VPS can send the same push itself.

## Options
1. Email through Healthchecks as the push (0168 as is). Works, but email is not the app the user asked for.
2. Web Push to the home-screen app, sent from the VPS; Healthchecks email as the backup.
3. ntfy. Refused by the user (#1970).

## Choice
Option 2. `modules/deadman/channels.py` gets `webpush:SUBS_FILE:KEY_FILE`: one push per alert and per recovered to every subscription. It imports the encrypt and VAPID code of `deadline_push.py` (no copy of the crypto). Both files get the `read_secret` checks (owner, mode 0600, no symlink). A 404/410 reply is reported as the send error and the file is left alone: the main host owns the subscription list. The `ntfy:` backend is removed; `ntfy:` in a spec is an error, never skipped.

Subscription copy (built in a follow-up of #2067): a NEW ssh forced command with its own key (one key per job, 0161), which reads one bounded JSON list from stdin, checks each entry's shape (https endpoint, p256dh, auth) and writes the copy atomically. Why not the deadman ping command: a stolen ping key could then replace the list and silence the push. The main host runs the sender when `push-subs.json` changes. Until then the file is copied by hand.

The VAPID private key reaches the VPS only through a gsu step the user approves (wiki/howto/install-clock-and-repair-run.md, step 4).

## Why
- The user asked for the app, twice.
- The push path does not need the main host, which is the whole point of a deadman.
- Two independent paths (push service, Healthchecks email): one outage never silences both. Healthchecks is also the third watcher (0159).

## Costs
- The VAPID key now lives on two hosts. A stolen copy lets someone send pushes to the user's app, nothing more (it cannot read the board).
- Not live-tested: waits on #1730 going live and the #1970 Phase 2 install.
