# Lesson: before adding a retry, run the failing call by hand; a query that is too big fails every time (#353)

Card #353 asked for a retry in tools/route-prs after three "unexpected end of JSON input" and HTTP 504 errors from `gh pr list`. Running the same call by hand on 2026-12-14 gave HTTP 504 three times out of three, about 11 s each. GitHub stops a GraphQL request after 10 seconds and answers 502 or 504 (https://docs.github.com/en/graphql/overview/rate-limits-and-query-limits-for-the-graphql-api, "Timeouts"). The query asked for every check of 100 PRs at once, and the repo had grown past 100 PRs with about 40 checks each. A retry would only have tried the same too-big query three times.

The fix: ask for the cheap fields of all PRs (1 s), and the checks of open PRs only (2 s). The retry stays, for real one-off blips. "unexpected end of JSON input" is the Go JSON error text, so it came from gh itself (an empty or cut-off reply from GitHub), not from our Python, which says "Expecting value" instead.

Rule: a call that fails "now and then" can be one that is close to a limit and grows over time (see rca 0018, the same list hit the argv limit). Time it by hand at today's size before choosing retry as the fix.

Check: run the call by hand a few times and time it. Fails every time, or takes close to the limit: shrink the request. Fails rarely and fast: retry.
