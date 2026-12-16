# Lesson: "rate limit exceeded" with points left: read the failing call's headers (#792)

On 2026-12-16 from ~10:40 CST every board call failed with "API rate limit already exceeded" while `gh api rate_limit` showed graphql ~2630/5000 left. I first called it a secondary (burst) limit. Wrong: `gh api -i graphql` on a ProjectV2 query returned `X-RateLimit-Resource: graphql`, `Used: 5000`, `Remaining: 0`, with a different reset time than a repository query on the same token (2629 left). So project queries counted against a separate, exhausted counter that `rate_limit` did not show. Board reads by the manager and all workers (one shared account) used it up.

Check: on this error, run the same kind of query with `gh api -i` and read the `X-RateLimit-*` headers; trust them over `gh api rate_limit`. Wait for that reset, do local work meanwhile.
