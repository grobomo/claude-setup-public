# Lesson: under a P0 an assign-of-N PR owned by another worker needs a takeover path, or nobody fixes it (#4597)
Topics: router

A rule that limits who may run (decision 0315) must also say who fixes work the limited owner cannot touch. When you add a "hold" rule, test the case where the only allowed worker is not the owner. Source: RCA 0138, #4209.
