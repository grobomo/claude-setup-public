# Lesson: GitHub GraphQL and REST have separate rate budgets, so per-item polling belongs on REST (#1374)
Topics: board-and-github workers

`gh pr view`, `gh pr checks` and `gh pr list` all use the GraphQL API; `gh api repos/...` uses REST. GitHub counts them in separate hourly budgets (5000 points each for a user token; see `gh api rate_limit`: `resources.graphql` and `resources.core`).

On 2026-12-18 GraphQL had 3335/5000 left 25 minutes after its reset while REST core had 4950/5000: one `pr view` + one `pr checks` per open PR per merge sweep spent about 400 GraphQL points an hour from self-merge-pr alone. When GraphQL runs out, every `gh pr ...` fails, including the router's card step.

- Poll one item at a time (a PR, its checks) with REST: `repos/R/pulls/N`, `repos/R/commits/SHA/check-runs` plus `repos/R/commits/SHA/status`.
- A PR's comments, reviews and head commit date: `repos/R/issues/N/comments`, `repos/R/pulls/N/reviews`, `repos/R/commits/SHA` (route-prs). Use `--paginate` with a per-item `--jq` filter: one JSON line per item, no `--slurp` needed.
- `gh pr checks` merges check runs AND commit statuses; over REST read both, or a status-only CI looks empty.
- Keep a fake `gh` in tests keyed on the API path, and assert the log has no `pr view` lines, so a later edit cannot slip back to GraphQL.
- Check with `gh api rate_limit --jq .resources` before and after a change.
