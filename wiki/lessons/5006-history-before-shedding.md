# Lesson: log a resource per minute with its cause (per cgroup) before writing any rule that sheds load on it (#5006)
Topics: monitoring

A one-time snapshot (host_busy) says the host is busy but not who made it busy, so a shedding rule built on it cannot pick what to slow down. The cgroup v2 `cpu.stat` `usage_usec` counter, read twice and divided by the seconds between, gives each unit's CPU share with no root and no daemon. Test such math with fake /proc and cgroup trees (env overrides), then break the divisor on purpose to prove the test sees it.
