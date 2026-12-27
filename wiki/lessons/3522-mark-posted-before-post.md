# Lesson: a once-only poster sets its posted flag before it posts (#3522)
Topics: testing
<!-- Index: Lesson: mark posted before posting (#3522) -->

tools/follow-up writes posted=1 before the card comment, so a crash after the post cannot post twice; a lost post is logged on stderr instead. The mutation that drops the flag fails the second-run cases (met-once, missed-once, item-once).
