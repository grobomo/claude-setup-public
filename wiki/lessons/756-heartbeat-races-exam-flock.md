# Lesson: a lock taken by a background child is not yet held when the parent asks, so count your own start (#756)

The router starts the automatic worker exam as a background child that takes `flock` on `exam-auto/lock`. The heartbeat, written in the same tick, asked "is the lock held?" to fill `exam_running`. The child had not locked yet, so the heartbeat said no exam was running, and a second exam could be started in the same tick. Fix: the tick remembers which worker it just started (`exam_now`) and counts that as running too, besides the flock probe.

Check: `tests/test_route_cards_to_workers.sh` reads `exam_running` from the heartbeat after a tick that starts an exam; it fails if the field is empty.
