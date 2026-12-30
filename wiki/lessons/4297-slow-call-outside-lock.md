# Lesson: never make a slow outside call (model, network) while holding a shared lock; save raw under the lock, do the call unlocked, then patch the saved row (#4297)
Topics: comms-app

serve-comms-app.py `updates()` ran a Haiku rewrite (up to 30 s) for each relayed note inside WATCH_LOCK, one lock for every chat, so one slow rewrite stalled every chat's poll (#3855 review). Fix: store the raw note under the lock, release it, rewrite, then take the lock again and replace the text if the event is still there. The raw text is the fallback, so a crash between the steps loses nothing.

Check: a test whose fake rewrite tries `lock.acquire(blocking=False)`; it must succeed (modules/comms-app/tests/test_relay_off_lock.py).
