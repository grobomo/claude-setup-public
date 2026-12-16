# GitHub rate limits: backoff, shared cards copy, health check (#669)

GitHub has two limits. The quota (GraphQL 5000 points an hour) and the
secondary (abuse) limit, which answers a burst of calls with HTTP 403
"secondary rate limit" even when the quota is nearly full. On
2026-12-15 the second one stalled the router and the board sync.
Source: https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#about-secondary-rate-limits
("wait at least one minute", honor `retry-after`).

What the tools do now:
- `tools/gh_limit.py` wraps gh for `tools/board`. Every call is logged
  (time, tool, first two gh words) to `~/.local/state/claude-setup/gh-limit/calls.tsv`.
  On a secondary-limit answer it writes "blocked until T" (every tool
  sees it), waits with jitter (the retry-after hint, else 60 s, doubling,
  at most 120 s), retries at most twice, then gives up. A tool that starts
  during a block longer than 120 s fails at once (rc 75) instead of adding to the storm.
- `board cards-json` (router, check-queued-cards, unblock-cards,
  dispatch-queued-cards) reuses one copy for 30 s (`BOARD_CARDS_TTL`, 0 = off).
  Any board command that changes a card drops it.
- `tools/gh-limit-check`: WARN (exit 1) when GraphQL remaining is under
  20% or a secondary hit was logged in the last hour. `--top` lists the
  top callers of the last 24 h (step 1 of the card).
- Test: `bash tests/test_gh_limit.sh` (fake gh, no sleeping).

Not done yet (split): the other tools still call gh directly (route-prs,
route-cards-to-workers helpers, secretary, doing, read-card). Move each to
`gh_limit.run` and read `--top` after a day to pick the worst. Then run
`gh-limit-check` from the status block or a timer.

## Slow board reads (#792)

`BOARD_STALE_OK=1 board list ...` (set by the session start hook and the status-now check) waits at most `BOARD_STALE_WAIT` seconds (default 4) for a refresh; if it is slower it prints "(copy N min old)" and the last saved copy, and the refresh finishes in the background. A card-changing command keeps the copy but marks it stale.
