# Lesson: run a broad fallback only when the precise source is missing; combining them reintroduces the overreach the precise one avoids (#1448)
Topics: testing workers

route-stop found a route's orphans two ways: the route's own cgroup scope (exact) and "any systemd child of the worker started after the leader" (a guess for old runs). It took the union, so with a scope the guess still ran and could kill an orphan of a later route of the same worker. Fix: scope if present, else the fallback, and the fallback skips pids that sit in any route scope.

- Test the precise path with a decoy that only the fallback would match; dropping the either/or must fail that test (#1400, #1448).
