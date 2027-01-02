# RCA: the GraphQL budget still ran out after #4746 (#5211)
<!-- Index: RCA: GraphQL budget still runs out || #5211, follows RCA 0178 -->
Topics: board-and-github

## Symptom
On 2027-01-01 the journal has GitHub rate-limit lines in 9 of 24 hours (13:00-21:59 CST, 660 lines). measure-worker-busy --causes: error/cards-json idle 126-151 min per worker, 689 min fleet-wide in 24 h. RCA 0178's fix (#4746, 2026-12-31) did not hold. Top GraphQL callers 20:00-21:00 CST on the manager host (card numbers): board with parent "systemd" 345/h, route-prs pr view 179/h, p0-support.py 132/h (155/h in RCA 0178), run-secretary.sh 128/h, route-merge-green-prs pr view 97/h. (Manager-host calls.tsv; this worker host cannot read it, so these are the card's numbers.)

## Cause chain (5 whys)
1. Readers hit the limit and cards-json failed. 2. Callers kept calling GraphQL while it was limited. 3. A failed read saves no shared copy (cards-v2.json), so the next caller sees a cold cache and asks again; the copy is the only thing that stops a repeat. 4. #4746 and #4913 only shortened the path when the read succeeded; nothing limits retries after a failure. p0-support.py (read by every status render) tried the live board read on every run while its copy was over an hour old. 5. The tests ran a reader twice against a fake board that always succeeded, so the failing-read loop was never exercised.

The "systemd" caller: tools/board `refresh_in_background` (#792) starts a detached `board cards-json` with start_new_session. When the parent exits, /proc shows systemd as its parent, so calls.tsv names no caller. Each failed refresh also starts again on the next reader (the pid lock only covers a running one). This is the best-fit reading of the code; the row count per cause needs the manager-host file (step 4 measures it after deploy).

## Why tests missed it
No test ran a reader twice when the board read fails.

## Why nobody noticed sooner
calls.tsv records callers, but the orphaned refresh showed as "systemd", so the top caller had no owner. No sensor compares calls per caller per hour (RCA 0178 follow-up, still open).

## Fix (this PR, part 1)
- p0-support.py: one live board read per 10 min, good or bad (stamp file). Test 13.
- tools/board sets GH_LIMIT_PARENT=board-refresh on the detached refresh and gh_limit.parent_name honours it, so calls.tsv names it. Tests 14, 15.

## Not done yet (follow-ups)
- run-secretary.sh: `board qa-close` reads cards with the 30 s copy age; give it the 300 s cards-json age or a failed-read stamp.
- Same failed-read stamp inside tools/board for the detached refresh (after the marker shows its real share).
- route-prs / route-merge-green-prs pr view (276/h): batch open PRs in one query (gh-call-diet plan step 4).
- Step 4 of the card: tally one hour of calls.tsv after deploy.

## System that prevents it
Enforced by: tests/test_cards_json_cache_readers.sh (test 13: a failing reader run twice makes one board call) and dl-954fc934 (step 4 tally)
Proof signal: rate-limit journal lines in 6 h after deploy: 0
Check: bash tests/test_cards_json_cache_readers.sh
