# Plan: gh call diet -- fewer GitHub API calls, same features (#4943)
<!-- Index: gh call diet (#4943) || inventory of gh callers, how to measure GraphQL points, research and build steps -->

Card #4943 (delegate dl-3d6586bf, supersedes dl-74bbb616). The user asked for a deep dive on how the fleet makes gh calls, then fewer calls with every feature kept, and faster, more resilient calls. This page is step 1 (inventory) plus the open steps. It changes no code.

## What is logged today

tools/gh_limit.py writes one row per gh call to `calls.tsv` in its state dir (`GH_LIMIT_DIR`): epoch, caller, first two args, sub-command, parent. Limit hits go to `hits.tsv`. Gaps found:

- Rows count calls, not GraphQL points. A `gh project item-list` costs about 205 points and a small query 1 (tools/board, comment near `projectV2`), so the call count hides the real spender.
- Callers named by a number (`5`, `10`) or `claude-XXXX-cwd` are shells or Claude sessions; the parent lookup did not reach a script name.
- A few rows are broken multi-line text (the first rows of the file on this host are shell lines), so any tally must keep only rows whose first field is an epoch.
- Each host has its own file; there is no fleet-wide view.

## Inventory: top callers

Static read of the callers the card names, plus what the logs show. Rate = who triggers it.

| Caller | Endpoint | Rate / trigger | Feature |
|---|---|---|---|
| board cards-json | GraphQL | each router tick; shared copy 30 s, cards-json up to 300 s (#669, #4913) | card list for the router |
| board sync-now | GraphQL | each tick (#219) | keep working cards in Now |
| board promote | GraphQL | each tick | move cards up |
| board is-open | REST issue view | per card | closed-card check |
| route-prs | REST api --paginate, pr list | per tick, 20 s cache (#1350) | PR state for routing |
| route-prs / route-merge-green-prs | pr view | one per open PR | checks, mergeable |
| unblock-cards | pr view | one per blocking PR | After: rules |
| read-card | REST api --paginate | per worker run | card text and comments |
| route-cards-to-workers | issue list, pr list | per tick | queue and busy workers |
| check-wiki-numbers, next-wiki-number | pr list, pr view | per push / per new file | wiki number clash check |

## Measurement on this host (worker host, 24 h to 2027-01-01)

From calls.tsv, rows with an epoch first field, last 86400 s: 3301 calls. Top rows:

```
1083 board api-graphql cards-json
 270 read-card api --paginate
 193 route-cards issue list
 148 (shell 5) pr list
 148 (shell 10) issue view
 129 board issue view is-open
 128 board api-graphql sync-now
 128 board api-graphql promote
  83 route-cards pr list
  51 check-wiki-numbers pr view
```

The card's numbers (16822 calls/day, 3152 cards-json) are from the manager host: this worker host sees about 5x fewer. So one host's file is not the fleet; step 1b must collect every host.

## Next steps (not done in this PR)

1b. Measure points, not calls: add the GraphQL `rateLimit { cost remaining }` field to the board queries, or log the `X-RateLimit-Used` header delta per call, as a new calls.tsv column (GitHub docs: rate limits for the GraphQL API, and REST "rate limits" page). Collect one hour from all hosts.
2. Research (rule 7): conditional requests with ETags (GitHub REST best practices says a 304 does not count against the primary limit: verify), one shared cache for all callers, one batched GraphQL query for all open PRs instead of a pr view each, slower timers for non-urgent data, REST core where GraphQL is tight. Existing tools: web search "gh api cache github".
3. Decision record with the cut list, a target (for example -50 % points per hour) and the resiliency rules: block only the resource that hit (lessons 792, 3560), back off with jitter, serve cached data with its age.
4. Build one caller per PR, top spender first (board cards-json), each with a before/after test on recorded output.
5. Measure again: calls and points per hour, board read p95.

Step 4 part done (#5211, RCA 0244): p0-support.py reads the board at most once per 10 min, and the detached board refresh is named `board-refresh` in calls.tsv. Open: run-secretary qa-close, a failed-read stamp in board, pr view batching.

Reddit: asked via broker.
