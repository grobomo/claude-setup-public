# Lesson: a new way to succeed must be taught to every checker that judges success (#331)

#286 let workers merge their own PRs. The router still judged a finished worker by "is there an OPEN PR for this card?". A self-merged PR is MERGED, not OPEN, so every worker that did the whole job was logged as "ended without a PR", got a failure count, and its card went back to Queued to be done again. The PR lookup (tools/route-prs) already returned merged PRs; one filter in the router threw them away.

When a change adds a new end state (here: merged by the worker), search for every place that classifies the old end states (`grep -n '"OPEN"'`) and decide what each should do with the new one. Guard against stale matches: a PR merged before this run started is not this run's result.

Check: for a new end state, a test that runs the full path to it and asserts it is not counted as a failure (tests C3s and C3o in tests/test_route_cards_to_workers.sh).
