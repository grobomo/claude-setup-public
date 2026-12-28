# Lesson: check a shared lock before writing a "done" stamp, or a skipped run looks like a finished one (#3734)
Topics: router testing

route-now wrote its stamp and then started the router; when a wake run held routes.db.lock the router exited quietly, but the stamp said "passed", so the next minutes printed "already passed" for up to ROUTE_NOW_QUIET (600 s). Test the lock first (non-blocking flock, the router's own lock_held) and keep the old stamp, so the next minute retries. The check-then-run gap is fine here: the router still takes the lock itself.
