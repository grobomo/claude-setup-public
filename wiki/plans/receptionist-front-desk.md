# Plan: receptionist front desk (part of #1728)
<!-- Index: Receptionist front desk || answer follow-up job, worker-request relay, chat badge, sticky notes (#3456) -->
Topics: comms-app workers

Status: planned. Part of #1728 (card #3456 writes this plan only; no code).

## Goal
The chat receptionist behaves like a front desk: it follows up on answers the user gave, relays a worker's request to the user, shows a badge on the chat button when something waits, and keeps sticky notes. Builds on [receptionist-relay.md](receptionist-relay.md) (status lines with no AI) and obeys wiki/ux-principles.md ([link](../ux-principles.md)) (tap targets, badge only what was asked, no sticky row that eats reading space).

## Design
- No new AI path. The app server writes plain lines; the receptionist stays on Read, Grep and Glob (decision 0240).
- Two local chain files in the state dir (0600), written only by the app server: `receptionist-activity` (what the desk did) and `receptionist-notes` (sticky notes). Each line holds the hash of the previous line, so an edit or cut is detected.
- One writer rule: every append goes through receptionist_chain.py, which takes a lock; the timer job calls it, it does not write the files itself. A head file (count and last hash) lets a cut tail be detected; a full rewrite by root is the stated limit.
- Test that the receptionist's allowed tools are exactly Read, Grep, Glob. Note text it reads is capped (400 chars) and screened, since it becomes model input.
- Input from users or workers is data: scanned like hand-overs ([receptionist-screen.md](receptionist-screen.md)), never run as instructions.

## Phases
1. Answer follow-up timer job, with the shared chain writer. Files: modules/comms-app/receptionist_chain.py (append, verify, one lock file), tests/test_receptionist_chain.py, a new timer script under modules/comms-app (named `check-answered-asks`), its systemd timer unit file in the same module, tests/test_answer_followup.py. It lists asks answered by the user and not yet acted on for N minutes and appends one activity line each. Done-test: a fixture with one answered and one fresh ask gives exactly one line; a second run adds none (idempotent); N is 30 minutes in the test; breaking the age check fails the test. Chain tests: edit, cut the last line and swap lines are each detected (a head file holds the line count and last hash); two parallel appends keep one valid chain.
2. Worker-request relay. Files: modules/comms-app/serve-comms-app.py (endpoint `api/chat/requests`), modules/comms-app/tests/test_worker_request_relay.py. A worker's "needs the user" request (read from the board snapshot, as the relay does; the endpoint is login-gated like the other chat APIs and shown ids are saved in chat-watch.json so a restart shows no duplicate) becomes a plain bubble in the chat, text cut at 400 chars and screened. Done-test: a fixture request shows once as a bubble with the card number; hostile text is flagged, not run; a repeated poll shows no duplicate.
3. Chat-button badge. Files: modules/comms-app/serve-comms-app.py (count in the page data), modules/comms-app/tests/test_chat_badge.py and the browser check in tests/take-screenshots.py. The unseen state is per chat sid, kept server side, so it survives a reload; it counts relay events from receptionist-relay too. Counts only unseen relays and requests; opening the chat clears it (ux-principles: badge only what was asked, #1730). Done-test: 2 unseen items show "2" on the button at 390 px, opening the chat shows none, the button is at least 44 px, and a note alone does not change it.
4. Sticky-note row. Files: modules/comms-app/serve-comms-app.py (`api/chat/notes`, append and read; a note is added by the user in the chat box, the server screens and caps it), modules/comms-app/tests/test_sticky_notes.py, ux-principles.md entry. One row inside the chat panel (not on the list page), capped height, scrolls inside. Done-test: a note appended by the server shows in the row; editing a past line or cutting the last one makes the read fail loudly; the row takes at most 20% of a 390x844 screen.

Order: 1 and 2 are independent; 3 needs 2; 4 needs the chain code from 1. Each phase is one PR under the size limit.

## Review (fresh subagent, 6 findings, each changed above)
1. Chain code had no owner or test: moved into phase 1 (receptionist_chain.py with its own tests).
2. Two writers could fork a chain: one writer rule through a locked module, parallel-append test.
3. Truncation went undetected: head file with count and last hash; cut-tail test; full rewrite by root stated as the limit.
4. Receptionist tools were not enforced and note input unscreened: allowed-tools test, note path, cap and screen added.
5. Phase 2 lacked source, auth, restart duplicates, N: board snapshot, login gate, saved ids, N = 30 min.
6. Badge state storage and tap size missing: per-sid server side, counts relay events, 44 px check added.

