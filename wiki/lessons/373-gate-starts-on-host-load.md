# Lesson: gate new work on host load and free memory (#373)

The 2 GB server stalled for 1h45 (load 30, OOM kills): the router kept starting runs while memory was gone, and the router itself was starved. Per-unit caps (MemoryMax) only limit one process; nothing stopped the router adding more.

Rule: before starting work, read MemAvailable (/proc/meminfo) and the 1-minute load (/proc/loadavg) and skip the start when low or high. Fail open on unreadable files, and make the paths env-overridable so tests use fakes (the real host must never decide a test).

Check: tests A9c-A9e in tests/test_route_cards_to_workers.sh. Removing the gate fails A9c and A9d.
