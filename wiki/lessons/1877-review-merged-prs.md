# Lesson: a review tool must accept every state a PR can reach before it runs (#1877)
Topics: workers testing

A PR that merges on green can merge before its auto-review starts, so a gate of "state must be OPEN" silently drops about half of all reviews. Accept MERGED too, refuse only CLOSED, and skip side effects that need an open PR (the .ok file). Test each state with a fake gh.
