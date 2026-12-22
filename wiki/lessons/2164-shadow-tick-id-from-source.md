# Lesson: key a shadow tick's journal rows by the source's own tick id, not the clock (#2164)
Topics: testing workers

A repeat tick must add nothing. The builds tick keys each row `shadow-builds-TICK-CARD` with TICK = the router heartbeat time, so a second run on the same heartbeat hits the hub's idempotency key; a wall-clock id would write new rows every run.

Also: when the router's own start is the "old" side, do not mark it a live run on the "new" side, or every match turns `unsafe`.
