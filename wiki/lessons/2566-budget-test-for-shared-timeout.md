# Lesson: when many jobs share one outer timeout, add a test that sums their worst case against it (#2566)
Topics: testing

Each user job had its own timeout, but they all ran inside one `timeout 15m` line. Nothing checked that the jobs together fit; a new job could silently push the tick over and cut off the rest. The budget test reads both numbers from the real files (the runner line and the manifests), so it fails on the PR that breaks the budget, not in production.
