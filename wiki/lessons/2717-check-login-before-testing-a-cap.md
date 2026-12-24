# Lesson: a cap flag test is void unless the run is logged in (#2717)
Topics: workers
A `claude -p` that prints "Not logged in" exits 1, which looks like a rejected flag. Detect that text first and report "unverified", not "rejected".
