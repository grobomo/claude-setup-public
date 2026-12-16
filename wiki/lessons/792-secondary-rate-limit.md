# Lesson: "rate limit exceeded" with points left is GitHub's secondary limit; back off (#792)

On 2026-12-16 at ~10:40 CST every gh call failed with "API rate limit already exceeded" while `gh api rate_limit` showed graphql 2650/5000 left. That is a secondary (burst) limit, not the hourly one: GitHub docs, "Rate limits for the REST API", section on secondary rate limits. Retrying at once keeps it tripped. All workers and the manager share one account, so their bursts add up.

Check: on this error, compare with `gh api rate_limit`; if points remain, wait minutes, do local work (git fetch of PR refs needs no API).
