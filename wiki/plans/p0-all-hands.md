# P0 all-hands mode (#381, from #379)

Status: draft, awaiting review.

## Problem

Focus (#282) set a card to P0 and told the manager, but it
never interrupted anyone (by design). On 2026-12-14 the
user focused #370 while all 3 workers were on hour-long
runs. Nothing visibly changed for about an hour (#379).

The user wants "all hands on deck": tap once, everyone
drops their card and works on this one until it is done.

## Behaviour

1. **One P0 button** in the header, beside Stop all.
   It replaces the per-issue Focus button, which sits too
   close to Send.
2. Tap P0, and the app enters pick mode: "Tap the card to
   make P0" plus Cancel. Tapping a card darkens it for
   about 1 s and does not open it. The button then reads
   "P0: #N". Tapping it again offers "End P0" (confirm).
3. Server: `POST /api/p0 {num}` (and `{end:true}`) writes
   STATE/P0 (card, who, when), sets Priority P0, and
   queues a secretary item of kind p0 (first in line).
   Only one P0 at a time: a new pick replaces the old one,
   and the old card goes back to P1.
4. Router, while STATE/P0 exists:
   - It hands out no new card, except the P0 card's
     sub-issues (cards marked "part of #N").
   - Each worker on another card is stopped the #326 way:
     save-worker-wip, then stop. Its row goes back to
     Queued, keeping its branch, so the next run resumes.
   - A fix run on the P0 card's PR is allowed.
5. Manager, on the p0 item:
   - Read the card. Split it into sub-issues
     (`tools/board add ... "part of #N"`, worker-ok, P0).
   - The router gives them out to the freed workers.
   - Coordinate: review and merge the sub-PRs; add more
     sub-issues as needed.
   - **Release** workers the card cannot use: write
     STATE/P0-release/NAME. The router may then give that
     worker normal cards again. Small P0s (like #370) need
     one worker, not three.
   - Done: the card goes to Verify, STATE/P0 is removed,
     and normal routing resumes.
6. The status lines show "P0 #N" for everyone involved.
   The app shows a thin red bar "All hands: #N" while P0
   mode is active.
7. Safety: STOP-ALL wins over P0. P0 never starts a run
   when the limits are high (same check as the router).
   A P0 that no one has touched for 2 h raises a FLAG on
   the card.

## Steps (one PR each, worker-ok)

1. Router: STATE/P0 gate, stop/save of other runs,
   release files, plus tests (fake workers).
2. Server: /api/p0, STATE/P0, secretary item p0, the
   old-P0 swap, plus tests.
3. App UI: P0 header button, pick mode, darken, label,
   bar; remove Focus. Read wiki/ux-principles.md first.
   Screenshots at phone width.
4. Manager prompt/hook: the p0 item tells the manager how
   to split, release and end. Stop hook: while P0 is set,
   other cards are not "next work".
5. Docs: README and howto; supersede #282 in its plan.

## Open points for review

- Do workers drop their card at once, or finish their
  current step first? Plan: at once, but the WIP is
  saved.
- A P0 set by a worker FLAG (not the user)? Out of scope:
  user-only.
