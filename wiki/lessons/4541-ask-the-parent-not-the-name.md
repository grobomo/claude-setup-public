# Lesson: an exec count names the tool; the parent's cgroup and command line name the caller to fix (#4541)
Topics: general

measure-cpu-load said "gh 2590" in 10 min, which reads like "the workers call gh too much". Sampling live gh processes for 10 s (parent PID from /proc/PID/stat field 4, its cmdline, the child's /proc/PID/cgroup) showed 71 of 73 under comms-app.service, parent `measure-worker-busy --causes`, each a `gh issue view N --json labels`. The fix target is one function, not "gh" in general (wiki/rca/0120-cpu-wait-idle-workers.md).

Check: before ranking a "fewer X calls" fix, sample X's parents for 10 s and name the top caller with its count.
