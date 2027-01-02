# Lesson: a review item about CI at a commit other than the merged head is moot (#4674)
Topics: workers testing

A review reads every commit of a PR, so its Fixes list can name CI red at an earlier commit. After the merge the head was green, so a card for it ends as DONE ALREADY. Filter such items against the merged head in code_fixes; keep missing-file and real code items.

Check: tests/test_followup_moot_items.sh.
