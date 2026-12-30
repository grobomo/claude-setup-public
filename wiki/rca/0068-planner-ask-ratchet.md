# RCA 0068: planner ask ratchet at 1 item
<!-- Index: RCA 0068: planner ask ratchet || cap_ask stuck at 1 (dl-ae470ce3, #1728) -->

## Symptom
From 11:00 CST on 2026-12-29 the planner asked for 1 item on every tick (before: 6-10). Median draft_s is 766 s at 1 item, 920-1280 s at 3-9 items.

## 5 whys
1. Why ask 1? cap_ask returned 1.
2. Why? It capped the ask at ASK_BUDGET * DRAFT_TIMEOUT_S / p90(draft_s / items).
3. Why is that small? At 1 item the whole fixed overhead (read, brief, post; about 700 s) counts as one item: p90 is about 954 s per item, so cap = 1050 / 954 = 1.
4. Why does it stay? An ask of 1 produces only 1-item rows, which keep p90 high: the cap feeds on its own output (a ratchet).
5. Why was it not caught? #4039 and #4120 tested a flat per-item cost; no test had rows with a fixed part.

## Options
- (a) Least-squares fit draft_s = fixed + per_item * n over the newest rows; cap = (budget - fixed) / per_item. Uses the data that exists; escapes the ratchet when any row has n > 1.
- (b) p90 of draft_s per n: needs many rows for each n; noisy.
- (c) Probe: double the ask after K ticks at 1. Cheap, but blind to the real cost.

## Choice
(a), with (c) as fallback when n has no spread (all rows the same size): after 3 drafts at 1 item, probe with 2; the next rows then give the spread for the fit. Same-size rows above 1 keep the old per-item rule. The timeout halving and the floor of 1 stay.

## Limits
A fit with a negative slope or fixed part falls back to the per-item rule. Fit uses means, so one slow outlier lowers the cap only a little; the timeout halving covers the tail.
