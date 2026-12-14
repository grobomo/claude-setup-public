# Lesson: change every reader of a comment tag before the writers (#421)

Comments were told apart by a prefix list ("[claude]", "[L2]", "[router]", workers) copied into five places: secretary, board, two comms-app files and the review report. Renaming a writer to "[L2 support]" would have made each reader treat Claude's own comment as the user's, so the secretary would queue it and the review report would call a card unanswered.

Rule: define the tag shape once as a pattern (`Ln service`), not a list. Switch all readers to it first, then the writers. Find readers with `grep -rn "startswith\|TAGS"`, not just by the old tag text. A test per reader that feeds it the new tag catches a missed one.

Check: `tests/test_secretary.sh` (collect skips the new tags) and the mutation of the pattern in tools/secretary failing S13/S14.
