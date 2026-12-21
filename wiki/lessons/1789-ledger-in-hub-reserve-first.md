# Lesson: a daily cap needs reserve-then-rank, not count-then-send (#1789)
Topics: board-and-github testing

Counting sends and then sending lets two callers both see "2 of 3" and both send. Write a try entry first, read the day's tries back in hub order, and send only if your rank is within the cap. A crash after the try under-sends, which is the safe side. Keep the count in the hub, not a local file, so a restart cannot reset it. Time-limit code (a 30 min stop) should read the hub clock so a test can move it.
