# Lesson: a "retry until up to date" rule needs a cap, or a fast-moving target livelocks it (#1523)
Topics: workers testing

The merge sweep refreshed a behind PR and waited for its CI; main moved again during every run, so the PR never merged and the whole one-slot queue stalled for hours. Any loop that waits for "nothing changed since I checked" can starve when changes arrive faster than one check takes.

- Pattern: retry a few times, then fall back to a cheaper safety test (here: do main's new commits touch the PR's files?) instead of the full one.
- Test it with a replay: let the target move on every tick and assert the loop finishes within N ticks.
