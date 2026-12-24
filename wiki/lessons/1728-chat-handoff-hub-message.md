# Lesson: a hub hand-off made of several POSTs needs one idempotency key per step, and the fallback must only run when the first step never landed (#1728)
Topics: comms-app testing
<!-- Index: Lesson: hub hand-off in several POSTs, one key per step (#1728) -->

Card #2752 moved the receptionist chat hand-off from `secretary add-local` to the hub: a task, a deadline for it, then a message to the secretary (modules/comms-app/post_chat_handoff_to_hub.py).

- Each POST gets its own Idempotency-Key from one hash of the hand-off (`chat-t-`, `chat-d-`, `chat-m-`), so a retry of the same chat makes no second task.
- Gap left open: if the task POST works but a later one fails, the add-local fallback also runs, so the chat can show up twice. That is the safe side (a duplicate, never a lost chat).
- Test pattern: load serve-comms-app.py with importlib, point HUB_SOCKET at modules/hub/stub/hub-stub.py, and a fake SECRETARY script that logs its argv. A dead socket path is enough to test "hub down".
- Switch rule (#2772): post to the hub only when `cutover.is_new("replies", STATE)`; nothing reads the message before that. Otherwise run add-local and log "add-local (replies not new)". A test needs both switch words: seed `$STATE/cutover/replies`.
