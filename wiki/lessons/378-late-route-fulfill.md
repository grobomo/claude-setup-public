# Lesson: 378: a held Playwright route can lose to unroute

A route handler that waits (route.fetch(), or a route held and fulfilled later) can be fulfilled after page.unroute() or a reload. Playwright then raises "Route is already handled!" and the test run stops.

**Lesson:** fix a flake class once for all call sites. One patch of Page.route (lib/safe_route.py) swallows only that exact error; a guard test fails if the patch is not installed before the first page.route.
**Lesson:** a one-off fix per handler (prefetching, #378 first part) leaves the other 40 handlers exposed.
