# Lesson: a gate keyed on a word matches the card that describes the gate (#3893)
Topics: board-and-github testing

The app-flow gate (#3854) called a card an app-screen card when its text matched "app screen", and called steps grep-only when "grep" appeared anywhere. The card that built the gate says both, so it could never reach Verify.

Rule: key a gate on a fact (a label, the files a merged PR changed) and on a command (a step line that runs grep), not on words in prose. Test with a card that talks about the gate and changes none of what it guards.

Check: tests/test_board_app_flow_gate.sh, case "#3854-like".
