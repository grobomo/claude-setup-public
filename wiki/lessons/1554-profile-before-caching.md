# Lesson: time each gh call before adding caches; one slow list can be 65% of a run (#1554)
Topics: workers board-and-github

route-prs took 11 s per call although it already had a list cache (#836) and a login cache (#1167). A timed gh wrapper (GH=script) showed one call, `pr list -L 100 --json statusCheckRollup`, took 7 s: 100 PRs x ~40 checks. `pr view N` for the 1-3 PRs a worker owns takes 0.8 s. Ask for the few rows you need, not all rows and filter.

Check: GH=/path/timing-wrapper tools/route-prs WORKER CARD; the wrapper logs ms per call.
