# Lesson: a state that blocks the closing command must be refused up front (#1419)
Topics: workers testing

`secretary defer` closed a review item, then `review-notes` refused it as "already deferred", so notes were posted by hand and the review card stayed open. Fix: defer is refused for review items (use review-notes when ready); review-notes reopens an already-deferred item. When one command can strand an item where the finishing command refuses it, block the first or let the second accept that state, and test both.

Check: `bash tests/test_secretary_review_card.sh` (tests 5 and 9).
