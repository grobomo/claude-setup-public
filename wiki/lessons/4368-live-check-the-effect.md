# Lesson: a live check must test the effect, not grep the code that should cause it (#4368)
Topics: testing deploy
<!-- Index: Lesson: live check tests the effect (#4368) || grep of a script proves it is installed, not that it worked -->

PR 3923 (#4360) shipped a live check that grepped run-cleanups.sh and ran the hermetic test: both pass when the job never runs. The card asked for the effect: cleanupPeriodDays in settings.json and no .jsonl.gz older than 8 days. A live check line may only be grep on tracked files, test, curl or `bash tests/X.sh`, so the effect check is a tracked script under tests/live/ (tests/live/check-transcript-retention.sh) with a hermetic test on a fake HOME that proves it fails on a bad home. Rule: when a live line can only look at tracked files, put the real-state check in a tests/live script and call it with `bash`.
