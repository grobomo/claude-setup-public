# Lesson: when a switch path can fail after taking a rate-limit slot, give the slot back (#1914)
Topics: comms-app testing

The Wake tap marks its per-name gap before acting. On the new (hub only) path a refused hub means nothing was sent, so the slot is released and the next tap works at once; otherwise the user waits 60 s after an error. Test both: error, then no gap left.
