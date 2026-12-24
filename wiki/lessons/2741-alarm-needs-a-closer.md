# Lesson: an alarm that files a card needs an owner that finishes it when the alarm clears (#2741)
Topics: board-and-github workers
<!-- Index: Lesson: an alarm that files a card needs an owner that finishes it (#2741) -->

The CI role filed infra and flake cards (#988) but nothing finished them when the job went green again, so about 10 stayed open and hid new ones (#1728). Whatever files a card from an alarm should also own the clear: pick a clear rule a script can check (here: the job's newest 3 runs on main since the card all passed), post the evidence (the run ids), and use the board's own finish path. On this board that path is `board verify N --no-test REASON`, not `board move N Done`: only the user's word closes an open card early (#167), and Verify closes by itself after the QA watch.

Check: `bash modules/claude/role-agents/tests/test_close_recovered_ci_cards.sh`.
