# Lesson: a card without its gate label is invisible to the router (#282)

**Lesson:** the user asked for an ETA on the focus button (#321). Its card (#282) had been "ready" for hours, but it had no `worker-ok` label, so the router never offered it to a worker. I had reworded it and set P1 earlier, but I never checked the one thing the router filters on. Two other Queued cards (#257, #283) were already merged and only looked open.

Check: `gh issue view N --json labels` shows `worker-ok` before saying "the next free worker takes it". Better: the router alerts on any Queued card nobody can take (#338).
