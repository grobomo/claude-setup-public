# Lesson: "memory leak" can be a cap smaller than app + child (#336)

- What: comms-app was OOM-killed at its MemoryMax=60M with swap full. A soak of 13,500 requests showed no growth: the app sits flat at 30 MB. But one `gh api` child is ~48 MB (Python `resource.getrusage(RUSAGE_CHILDREN).ru_maxrss`), and children count against the parent unit's cgroup (systemd.resource-control(5)). 30 + 48 > 60, so any poll burst killed it.
- Fix: measure first; raise the cap (MemoryHigh=100M, MemoryMax=160M), allow at most 2 gh at once (semaphore), bound the one unbounded cache (ISSUE_CACHE, 20 entries).
- Restart: `StartLimitIntervalSec=0` turns the start limit off (systemd.unit(5)); `RestartSec=10`, `RestartSteps=5`, `RestartMaxDelaySec=300` (systemd >= 254, systemd.service(5)) make a crash loop slow instead of final. The #245 "stay failed" loop guard had made three OOM kills a permanent outage.
- Check: tests/test_comms_app_memory.sh (soak, cache bound, gh concurrency, unit keys). After deploy: `systemctl --user show comms-app -p MemoryMax -p RestartSteps -p StartLimitIntervalUSec`.
- Not tested: a real kill and restart, because workers may not run units. Do it once by hand: `systemctl --user kill -s KILL comms-app`, expect it back in about 10 s.
