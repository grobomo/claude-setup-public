# Lesson: substring dedup only works if the card title contains the key (#988)

`file-role-cards.py` skips a card when its key is inside an open card title (same rule as report-ci-health). My first test used key "job-x" with title "Fix job x": the key was not in the title, so the second run filed again. The test, not the code, was wrong, but the same trap hits a role prompt: tell the agent to put the key in the title. An empty key matches every title, so it is rejected first.

Check: `bash modules/claude/role-agents/tests/test_file_role_cards.sh`
