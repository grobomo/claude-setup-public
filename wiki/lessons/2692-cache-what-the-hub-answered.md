# Lesson: a tick that replays every idempotent call costs O(all history); keep a cursor and the answered keys in a state file (#2692)
Topics: deploy-and-services testing

- Idempotency keys make replays safe, not cheap: 500 deadlines past 100% meant 2000 POSTs every tick, plus a full event re-read, and the 3 min unit limit killed the tick.
- Fix: save the last event id and the keys already answered (atomic write via os.replace); a missing or bad file falls back to the old full read.
- Add a time budget below the unit limit, so a burst is spread over ticks instead of a timeout that sends nothing new.
