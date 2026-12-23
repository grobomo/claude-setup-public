# Lesson: write the once-a-day stamp only after the post worked (#2257)
Topics: testing

A once-a-day poster that stamps first loses the day when the post fails. Stamp after success, and test it with a failing fake poster plus a `--now` clock, so the test needs no real time or network.
