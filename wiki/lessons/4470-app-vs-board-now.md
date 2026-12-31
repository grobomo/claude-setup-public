# Lesson: the app's Now is one card per agent task line, not the board's Now status, so a second manager Now card shows as Queued (#4470)
Topics: comms-app board

The board (GitHub Status field, board-snapshot.txt) had three manager Now cards (#4390, #4441, #4443); the app showed one. Cause: `now_override` in modules/comms-app/serve-comms-app.py (#219) rewrites the board copy so Now = the fresh task lines from `now_numbers` in modules/claude/continuous-work/record-claude-status.py. Each agent has one task line, so the manager can own only one Now card in the app; every other board Now card is shown as Queued. Not a {grace} filter, not routes.db, not a stale copy.

Proof: tests/test_app_shows_manager_now_cards.sh feeds three board Now cards and one manager task line; the app view keeps one Now. `EXPECT_FIX=1` is the red test for the follow-up.

Rule: when two views disagree, look for a function that rewrites one copy before blaming staleness. Which view is right (board or task line) is a decision; it is not changed here (#4470 says no one-card rule without a decision).
