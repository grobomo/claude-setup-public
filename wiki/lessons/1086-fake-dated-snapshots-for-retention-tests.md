# Lesson: test retention with fake-dated snapshots and fixed dates, and assert bounds the policy guarantees (#1086)

`restic backup --time "YYYY-MM-DD HH:MM:SS"` makes snapshots with any date, so a retention test needs no waiting. Date them from a fixed "now", not the clock. Assert only what the policy guarantees (newest kept, the 24th newest hour kept, a surplus hour gone, total at most 24+14+8+12, other tags untouched); an exact count depends on how the keep rules overlap. restic is not on the worker host: the stub half checks the exact `forget` arguments, the real half skips loudly.
