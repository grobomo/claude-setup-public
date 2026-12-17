# Lesson: substring dedup only works if the card title contains the key (#988)

`file-role-cards.py` skips a card when its key is inside an open card title (same rule as report-ci-health). My first test used key "job-x" with title "Fix job x": the key was not in the title, so the second run filed again. The test, not the code, was wrong, but the same trap hits a role prompt: tell the agent to put the key in the title. An empty key matches every title, so it is rejected first.

Check: `bash modules/claude/role-agents/tests/test_file_role_cards.sh`

Fix (review of PR 747): do not rely on the prompt. `recheck` forces the key into the title (`KEY: TITLE`). Also reject keys under 6 chars: `board list` lines hold worker names and labels, so a key like "ci" matches everything and silently files nothing. And `board add --label` needs the label to exist: create `role:NAME` first (`gh label create --force`).

**Lesson:** when dedup is a substring match on text you do not control, enforce the match input in code, and set a minimum length.
