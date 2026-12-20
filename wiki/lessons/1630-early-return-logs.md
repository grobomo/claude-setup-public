# Lesson: every early return of a periodic job must write its own log row, or a gap looks like "no data" instead of a cause (#1630)
Topics: workers
The router returned on a held lock and on a failed cards list without a tick row, so 58 min of skipped ticks showed as "no-data" on every worker (#1630, #1586). Now each skip writes one "error" row per worker with a why (lock-held, cards-json: ...). Check: grep a job for `return` before its logging call; each one needs a row.
