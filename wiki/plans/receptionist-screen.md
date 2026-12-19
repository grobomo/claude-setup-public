# Plan: screen receptionist hand-overs (#80)
<!-- Index: Screen receptionist hand-overs (#80) || step 1 building -->

Status: done 2026-12-08 (#80): step 1 built (screen_text() flags only, via agent_firewall.scan; item still queued). Step 2 (Prompt Guard on a bigger host) is parked: only if the user wants it.

## Goal (user, #80)
The receptionist passes chats to the secretary "after a security
scan to make sure there's no malicious request".

## Design
- Boundary (exists): receptionist has read-only tools; hand-over
  is a local queue item; Claude reads it as data, not instructions.
- Screen (new): heuristics in serve-comms-app.py route_chat() check
  the chat text before queueing. On a hit the item title starts
  "SUSPECT (reasons):" and the item is still queued (never dropped:
  the user may be quoting something on purpose).
- Checks: instruction phrases ("ignore previous", "system prompt",
  "you are now", "run this command"), hidden/format Unicode
  (zero-width, bidi), long base64-like runs, URLs, shell pipes
  like "| sh" / "curl ... |".

## Steps
1. screen_text() + use in route_chat(); unit tests with clean and
   bad samples; restart comms-app; real chat test.
2. Optional later: Prompt Guard 2 22M on a host with more RAM
   (this one has ~450 MB). Only if the user wants it.

## Rollback
Revert the commit; restart comms-app.service.
