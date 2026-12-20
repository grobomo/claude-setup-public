# Lesson: an idle alarm must ignore ticks that carry no verdict, and respect built-in waits (#1668)
Topics: workers testing

Two false idle alarms came from the tick log. A tick that lost the router lock is logged as state "error", why "lock-held", with queued_ok 0: LOW-SUPPLY counted it as a free worker with no cards, and SLOW-DISPATCH counted the lock time as dispatch delay. And SLOW-DISPATCH limit (120 s) was under the 180 s settle gate between starts, so a normal gap fired it when no gate rows were logged.

Fix: lock-held rows are skipped (they end a wait); the limit is settle + 60 s. A card in Verify (row state review) did not alarm: test F4 pins that, it passed before the fix.

Check: tests/test_worker_alarm.sh cases F1-F4; mutating either fix fails F1/F2/F3.
