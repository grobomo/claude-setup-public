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
