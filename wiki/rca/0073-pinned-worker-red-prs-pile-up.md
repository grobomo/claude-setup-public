# RCA 0073: a pinned worker's red pin-step PRs piled up with no fix run
<!-- Index: RCA 0073: pinned worker red PRs pile up || pin-step PRs had no route row, so no fix run (#4209, #1728) -->

## Symptom
A worker pinned to #1199 had four open pin-step PRs (#3729, #3747, #3753, #3761) red in CI, and routes.db had 0 fix rows for each of them (card #4209). The router kept starting new pin-steps instead, so red PRs grew by about one per pin-step.

## 5 whys
1. Why no fix run? check() starts fix runs only by walking routes rows, and a pin-step PR gets no routes row: pin-step runs live in their own pin_steps table (#3580).
2. Why did no other path catch it? In the main loop the pinned verdict (`pin_step`, then "pinned") ends the worker's turn with `continue` before the p0 standby-fix and orphan_sendback paths.
3. Why would orphan_sendback not help anyway? It runs only under a P0 and skips red CI on purpose (#1791: red CI "stays held").
4. Why was the gap missed? Pin-step (#3580) added a new kind of PR producer without asking "who fixes what it produces?"; the fix flow was built for card runs only.
5. Why did nothing flag it? No check counts open red PRs per worker against fix rows; the pile-up was seen by hand.

## Fix (#4209)
`pin_fix()` in tools/route-cards-to-workers runs before `pin_step()`: the pinned worker's own open PR on its pin card or a pin-of-N card that is red, conflicting or sent back gets a route row (state review) and one fix run through the normal `fix()` (same caps, one run per worker). The tick output logs "fix run before any pin-step (#4209)". Test: tests/test_route_pinned_red_pr_fix.sh.

## Fix did not start (follow-up, #4288)
Seen 2026-12-29: "fix start failed: ... rc=2 route-start: #1199 has a manager label"; fix_starts for PR 3729 at 22:49, 22:59, 23:12.
1. pin_fix calls fix(), which calls launch(): the normal --fix start.
2. route-start calls worker_card.held_back(), which refuses manager and blocked cards.
3. The --assign-step branch skips that check, so steps start on the held card but fix runs did not.
4. tests/test_route_pinned_red_pr_fix.sh fakes route-start (ROUTE_START_CMD), so the refusal never ran in a test.
5. fix() counts the round before the start, so each refused start burned a round.
Fix: held_back(names, assigned=True) lets a fix or wake run through for the assigned worker (worker_card.assigned_to); a plain start still refuses. A start refused with rc=2 gives the round back (not_counted, no fix_starts row) and prints "fix start refused: REASON (round kept)". Test: tests/test_route_fix_assigned_held_card.sh runs the real route-start. The manager and blocked labels stay on the card.

## Open
- The pin-step prompt (PIN_STEP_RULES in tools/route-start) should also say "fix your own red PR first"; left to a later card because open PR #4205 edits that file.
- A check that counts open red worker PRs with no fix row would catch the next producer of this kind.
