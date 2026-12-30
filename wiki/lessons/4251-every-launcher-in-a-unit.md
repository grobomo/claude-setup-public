# Lesson: a fix for "& dies with the unit" must go to every launcher, so test the launch inside a fake unit (#4251)
Topics: deploy-and-services

Lesson 1654 and the router's launch_detached (#2513) already used systemd-run, but tools/route-act still started sync-now with `setsid ... &` from inside the router's unit, and its tests ran outside any unit, where `&` works. A cheap hermetic stand-in for a cgroup: give the "unit" a marker env var (children inherit it), and when the caller exits kill every process whose /proc/PID/environ has it, repeating a few times so late forks die too. Gotcha: a per-process scan loop is slower than a 2 s fake job, so the bug passes unseen; use one `grep -lsxz MARK /proc/[0-9]*/environ`.
