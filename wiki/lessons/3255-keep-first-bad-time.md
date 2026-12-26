# Lesson: a "bad for too long" check needs the first-bad time stored, not just the current state (#3255)
Topics: testing

A sensor that alerts after a state has lasted N days cannot work from a snapshot ("unsealed now"). The writer must keep the time the state first turned bad, carry it forward while the state stays bad, and reset it when the state turns good. Also stamp each write with its own time, so the reader can tell a stale file (writer died) from a good one and fail closed.

Test it with the time moved back in the file (no sleeping): seal.json gets an older `since`, the next tick must keep it.
