# 0223 Replies shadow: compare a fixed sample, not every item (#3070)
<!-- Index: 0223 Replies shadow sample || accepted-by-worker, pending manager review -->
Topics: workers testing

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, modules/phase5/replies_shadow.py:58); was proposed 2026-12-25. Part of #1728 (card #3070). Replaces choice (b) of [decision 0214](0214-replies-shadow-throughput.md) (2 drafts per tick) and supersedes the counting of [decision 0206](0206-phase5-agreement-bars.md) (every item is a row) for the replies pair. Neither record is edited. The bars and the floor of 0206 (20 compared items or 24 h) stay; they now count sampled items only.

## Context
One draft per 5-min tick gives at most 288 drafts a day. The last 24 h had 475 rows (missing 314, differs 71, match 37, extra 31, unsafe 22) and 65 draft timeouts, so "missing 0 in 24 h" cannot pass by drafting every item. Plan: [replies-shadow-throughput](../plans/replies-shadow-throughput.md).

## Options
- (a) Every item, more drafts per tick (0214 choice b). 2 per tick = 576 a day at best, still near the arrival rate, and doubles cost; 3 per tick breaks the 900 s unit limit.
- (b) Fixed sample by item id. Cost capped, no content or time bias, missing can reach 0.
- (c) Drop the missing bar. Hides the gap instead of fixing it.

## Choice
(b). `sampled(id)`: first 8 hex chars of sha256("replies-sample:" + id), base 16, mod 100 < `PHASE5_SAMPLE_PCT` (env, default 30, clamped 1..100). The tick drafts only sampled items, same order; `compare` gives an unsampled item no row (not missing, not extra). `tools/shadow-report replies` prints the percent and the sampled count.

## Why
A hash of the id is the same on every tick and host, and does not look at content or arrival time, so the sample is unbiased (Statsig, cited in the plan). 30% of 475 is about 140 items a day, under the 288 ceiling with room for retries and timeouts, and far above the 20-item floor.

## Undo
Set `PHASE5_SAMPLE_PCT=100` (every item, old rows exactly; tested) or revert the PR.
