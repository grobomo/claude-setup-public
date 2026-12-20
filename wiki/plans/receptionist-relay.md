# Plan: receptionist relays secretary updates (#80)
<!-- Index: Receptionist relays updates (#80) || built -->

Status: done 2026-12-09 (card #80). Built: add-local prints the id, chat-watch.json, api/chat/updates, poll + bubbles (serve-comms-app.py).

## Ask (user, #80, 2026-12-09)
"if the secretary accepts the issue I'd like receptionist to relay
the info to the chat automatically and track it as changes happen
... Just like a customer talking to a receptionist and waiting for
work to be done".

## Design
No AI in the relay: the comms-app server writes plain status lines.
Zero tokens, no new injection path, fits the RAM limit (one Claude).

1. Routing a chat: `secretary add-local` prints the new item id; the
   server saves `sid -> item` in `chat-watch.json` (state dir, 0600).
2. Events, found by comparing with the last seen state:
   - item given: "The secretary is on it now."
   - item done: my closing note (Claude's answer). A note that
     starts with `#N` links issue N.
   - linked issue: board column change ("#N moved to Done") and
     each new [claude] reply in the outbox (first 400 chars).
3. Chat page polls `api/chat/updates?sid=` every 20 s while open
   and shows each event as an "update" bubble. sid moves to
   localStorage so updates survive closing the tab.
4. Next question in that chat: unseen events go to the receptionist
   as server text, so it can answer "what happened?".

Sources trusted: secretary DB (read-only), board snapshot, outbox
(my own text). User chat text is never echoed as an update.

## Steps (tests first)
1. secretary: add-local prints the id (+ test).
2. server: watch file, updates endpoint, events (+ tests, break).
3. chat page: poll + bubbles; receptionist gets unseen events.
4. Changelog, lesson, reply on #80.
