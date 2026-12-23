# Lesson: a poster that says through the secretary must pass the L4 service voice, and be listed (#2544)
Topics: testing workers

The daily brief posted with the gated voice, so the evidence gate refused it. The poster list (tests/claim-gate-posters.txt) is only checked when a file under tools/ or modules/ changes, so the missing entry went unseen.

Check: tests/test_post_daily_briefing.sh asserts the fake secretary got `--as L4 service` before the card ref; claim-gate-1607.conf now runs the claim gate tests for any tools/ or modules/ change.
