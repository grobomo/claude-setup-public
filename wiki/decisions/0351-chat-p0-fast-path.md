# Decision 0351: P0 chat fast path, part 1 (#4993)
<!-- Index: 0351 P0 chat fast path || part 1: idle wake only (#4993) -->
Topics: workers

Status: accepted (part 1 of #4993).

## Context
A P0 request from the receptionist chat waited the 5 min grace, because `secretary urgent` counted only watchdog and desk-urgent items. A busy session is only reached by the Stop hook.

## Choice (this part)
- The server tags the chat hand-over title "P0 " when the receptionist answer has a `Priority: P0` line, and keeps it in the local queue (not the hub), so the secretary sees it.
- `urgent()` counts waiting chat items titled "P0 ..." (also behind a SUSPECT tag). The wake timer then skips its quiet rule, so an idle manager is woken on the next tick.
- Chat text is never typed into the session: the wake line stays counts only.

## Not done, and why (split for follow-up cards)
- Step 1 research (Claude Code docs on text typed while busy, Esc, ctrl+x ctrl+s; Reddit and Stack Exchange): not done here. No Reddit access; the ctrl+x ctrl+s claim is unverified.
- Steps 3-4 (nudge a busy session, Esc interrupt): need Step 1 and the #3332 security decision; typing into the session is a security boundary.
- Step 5 ("sent to the manager HH:MM" in chat) and live pickup timing.

## Why a P0 skips the hub
Other chat hand-overs post a hub message and a task with a due time (#2752). The wake reads only the local queue (`secretary urgent`), never the hub, so a hub-only P0 would wait for the grace. A P0 therefore goes local only. The cost: no hub task and no due time for it. The handoff log line says "add-local (P0 fast path)". Follow-up: give a P0 a hub task as well, once the wake reads the hub.

## Timing limit
The wake timer (`claude-wake.timer`) ticks every 2 min (`OnUnitActiveSec=2min`). So an idle manager picks up a P0 within about 2 min, not the 1 min the card asks for. Reaching 1 min needs a faster tick or an event trigger; not done here. No live chat-to-pickup timing was measured.

## Tests
- tests/test_secretary_p0_chat_urgent.sh: urgent() counts.
- tests/test_comms_chat_p0_fast_path.sh: a `Priority: P0` answer gives a "P0 " title, kept local; P1 does not.
