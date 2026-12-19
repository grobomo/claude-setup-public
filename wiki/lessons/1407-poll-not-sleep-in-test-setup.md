# Lesson: a fixed sleep in a test's reset step multiplies by every case; poll for the ready state instead (#1407)
Topics: testing

The office-watchdog test (#1368) ran 30 s, half of it idle: `reset` slept 0.2 s after starting a background lock holder, and ran ~80 times. Two fixes cut it to about 13 s with the same 113 cases:

- Keep the holder alive across resets when nothing killed it, and when a new one is needed, poll (`while flock -n LOCK true; do sleep 0.01; done`) until it really holds the lock.
- A loop of 41 real runs to prove "nothing happens from streak 7 to 47" became streak 7, 8, then a preset jump to 47. A mutation of the `== 6` rule to `>= 6` still fails it.

Check: compare `time` real vs user+sys. A big gap means the test waits, not works.
