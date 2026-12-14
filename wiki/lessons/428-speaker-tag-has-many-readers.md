# Lesson: a speaker tag has many readers; rename it in every reader, keep the old value (#428)

Changing the tag the manager writes ("[claude]" -> "[L4 claude]") is not one edit: every tool that recognises our own comments by prefix must accept both the new and the old tag. Missing one makes our comment look like the user's.

**Lesson:** before renaming a marker, `grep -rn` the old string across tools/ and modules/ and list its readers (here: secretary, board, report-ask-answers, route-start, route-prs, comms-app). Keep the old value in the lists so old comments still match.

Check: delete the new tag from one reader's list; a test must fail (done for board and route-prs).
