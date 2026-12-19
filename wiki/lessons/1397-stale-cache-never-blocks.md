# Lesson: a stale-while-revalidate cache must serve a copy of any age (#1397)
Topics: comms-app

A cache that serves stale copies only up to an age limit (here 300 s) still blocks the request once the limit passes: after an idle spell the next tap waited 16-40 s for GitHub. Serve any existing copy and refresh in the background; only a cold start or an explicit fresh read may wait.

**Lesson:** when you mutation-test, make sure the mutated branch is reachable (an earlier `if` hid my first mutant).
