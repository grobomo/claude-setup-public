# Lesson: a follower needs two dedupe keys, event id and last-move state (#1809)
Topics: hub

Replays are stopped by the last event id seen; loops with another follower by recording the move made (card -> column). Test both with a mutation each: dropping either must fail a test.
