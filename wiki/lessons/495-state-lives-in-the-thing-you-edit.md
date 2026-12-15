# Lesson: keep "did I already post this?" state in the target itself (#495)

The one-ask-for-the-queue job runs again and again (timer, after each move). To stay idempotent it must know what it posted last. A local state file would drift from GitHub (deleted comment, second machine). Instead each ask ends with a hidden `<!-- queue-ask:HASH -->`, where HASH covers the card list. Next run: read the issue's comments, take the newest mark, compare with the hash of what it would post now. Same hash: post nothing. Queue empty: post one "withdrawn" comment with mark `empty`, and never a second one.

Also: find the target by EXACT title (`==`), not "contains". A mutation to `in` was caught by the "Approval queue 2" test.

Check: `bash tests/test_approval_queue_ask.sh` (12 tests). Mutation: replace the hash compare with `False`; tests 6-11 fail.
