# Lesson: a primary rate limit blocks one resource, so read rate_limit and block only that one (#3560)
Topics: workers testing

A primary "API rate limit exceeded" answer used the secondary-limit path: one shared block file, sleeps, retries. That stalled every gh call, though the REST (core) and GraphQL buckets are separate and often only one is spent. gh_limit now asks `gh api rate_limit` and writes `blocked-core` or `blocked-graphql` (the reset epoch); calls to that resource fail rc 75 at once, the other runs. A failing rate_limit blocks REST for 60 s. If nothing shows as spent (#792), the old sleep-and-retry path stays. `gh api PATH` is core; `api graphql` and all porcelain commands are graphql.

Check: bash tests/test_gh_limit.sh (GL27-GL35), bash tests/test_gh_shim.sh (S30-S31).
