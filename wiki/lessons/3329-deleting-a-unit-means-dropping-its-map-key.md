# Lesson: when you delete a unit file, drop every map key that names it, and say so in the PR (#3329)
Topics: wiki-and-docs board-and-github

#2959 deleted ci-health.timer and also removed `"timer": "ci-health.timer"` from modules/phase5/report-tasks.json. The review asked why. Reason: tests/phase5/test_replies_live_map.py reads each `timer` key and maps it to a file; a key naming a deleted file is a dangling reference. The edit was right but unmentioned.

- Reverting would leave a key pointing at a missing file.
- Name every file touched outside the card's list in the PR body, with the test that needs it.
