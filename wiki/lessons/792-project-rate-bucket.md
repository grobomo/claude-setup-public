# Lesson: "rate limit exceeded" with points left: read the failing call's headers (#792)

On 2026-12-16 from ~10:40 CST many gh calls failed with "API rate limit already exceeded" while `gh api rate_limit` showed graphql ~2630/5000 left. It was not a secondary (burst) limit. `gh api -i graphql` showed two counters for the same token: one with `Used: 5000`, `Remaining: 0`, one with ~2630 left, each with its own reset time. Which one a call hit changed from call to call (a project query and a login query swapped places a minute apart). Cause not known; the shared account (manager plus all workers) used one up.

Check: on this error run `gh api -i graphql -f query='{viewer{login}}'` a few times and read `X-RateLimit-Remaining` and `X-RateLimit-Reset`; wait for the exhausted counter's reset. REST calls (`gh api repos/...`) use the separate "core" counter and kept working, e.g. to open a PR.
