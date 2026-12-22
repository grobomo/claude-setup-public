# Lesson: when a reliable "more work" signal exists, treat its absence as "done" instead of asking a human (#2019)
Topics: workers board-and-github
<!-- Index: Lesson: a merged full PR means Verify, not the manager (#2019) -->

The start path flagged every merged PR to the manager "in case the card is split" (#333). Since #1817 a split card says so in its PR title ("part of #N", "PR n of m"), so a full PR is a reliable "done". Sending it to a human anyway parked card 1900 in Queued. Keep the human path only as the fallback when the automatic step fails.
