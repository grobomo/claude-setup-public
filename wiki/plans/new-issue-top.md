# Plan: new issues at the top of Queued (#149)
<!-- Index: New issues at the top of Queued (#149) || building -->

Status: done 2026-12-11 (#149, `new` flag; sort changed by #244).

Update 2026-12-12 (#244): the user asked for priority first. Queued now sorts by priority, then new first within the same priority; the "new" marker stays.

Problem: Queued sorts by priority. A new
issue gets P3 from the form (#150), so it
lands under every P1/P2 card and the user
cannot find it.

## Rule

"New" = in Queued and has no comments.
- Shown first in Queued, tagged "new".
- My triage reply (a comment) clears it;
  the card then drops to its P place.
- Why comments, not priority: the form
  always sets P3, so "no priority" never
  happens for app-made issues.
- Cost: none. GitHub's issue list already
  carries `comments` (a count).

## Steps

1. issue_list: `new` flag; sort key puts
   new Queued cards first.
2. List UI: small "new" tag on the card.
3. Tests: new card first; a commented
   card sorts by P; Verify card with 0
   comments is not "new" (mutation).
4. Secretary: `next` already hands me new
   issues; triage = reply + priority.

## Later: pins (#145)

Same sort key: priority first, pinned
first within a priority. Built after #144
(floating header).
