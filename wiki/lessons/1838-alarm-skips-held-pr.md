# Lesson: an alarm must skip what the router holds on purpose (#1838)
Topics: workers testing

The router holds a fix run until a P0 ends (#555), while the watchdog still escalated the same PR as OLD PR. When one tool holds work on purpose, every alarm that counts its age must read the same hold (here STATE_DIR/P0 plus the card label p0-of-N) and fail closed: an unknown lookup keeps the alert.
