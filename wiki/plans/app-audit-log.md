# Plan: app audit log -- who did what (#177)
<!-- Index: App audit log: who did what (#177) -->

Status: done 2026-12-12 (agreed on #177; built and tested).

## Goal
Each person on the VPN can be told apart in the todo app, so we can see who commented, reacted, pinned or created what (from #169).

## Design
- **Who = WireGuard address.** Each VPN peer has a fixed address, and only its key can use it, so the address names the person. The peers script (`modules/network/wireguard/manage-wireguard-peers.sh`) writes a names file (`address=name`, no keys, mode 644) on every `add`/`remove`, and on the new `sync-names` command. The app reads it (`WG_PEOPLE_FILE`); a private override can rename. Unknown address = `guest`.
- **What is logged:** one JSON line per accepted action: time, who, address, action, issue number. Never the message text (tested by planting a secret word in a comment).
- **Where:** `app-audit.jsonl` in the app's state folder, mode 600. Lines older than 90 days are dropped.
- **Refused actions are not logged** (bad input, wrong token). A broken log file never blocks the action; the error goes to the app log.
- **View:** an `/activity` page (newest first, last 50, issue links), linked from settings.

## Rollout
1. Ship app + script changes (tests: comms app, peers script).
2. One short sudo window: run `sync-names` once so the names file exists. Sudo plan posted on #177 first.

## Test evidence
Comms-app tests AL1-AL7, peers-script tests; planted bugs caught (see #177 comments).
