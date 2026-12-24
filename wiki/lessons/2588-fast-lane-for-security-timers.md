# Lesson: a 1-min tamper-copy job goes in the fast lane, never a loop or a longer gap (#2588)
Topics: clock

forward-browser-log copies the browser log every minute so a compromised browser has about a minute to erase it. A 15-min tick would widen that gap and a loop inside the timeout would overrun the tick; the 1-minute lane (decision 0198) keeps the cadence with one copy per run. A tamper alarm exits 0 in the job because the health check owns the P1 card and a failing exit would fail the shared tick every minute.
