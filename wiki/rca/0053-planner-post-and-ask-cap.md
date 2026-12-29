# 0053: planner posts time out at a fixed 60 s, and its ask cap never switched on
<!-- Index: RCA 0053: planner post timeout and ask cap || 12 of 74 ticks lost a finished draft to a 60 s post cap; the #4039 cap waited for a new field (part of #1728) -->

Found: 2026-12-29, manager, from a LOW-SUPPLY alarm (0 startable cards for 2 free workers; 105 worker-ok cards held back by the P0). Part of #1728.

## Symptom
During the P0 (#1728) workers start only planner cards, so a tick that posts nothing is a supply gap. In the 24 h to 10:51 CST on 2026-12-29 the planner ran 74 ticks: 42 posted, 12 post-timeout, 12 refused, 7 error, 1 pii (planner-ticks.jsonl). Each post-timeout came after a finished draft of 668-1339 s (3-8 items). The 10:49 tick asked for 9 items and hit the 1500 s draft timeout (feed 170200 bytes).

## Cause chain
A. Post timeout
1. Why did 12 ticks end in post-timeout? post_once runs `tools/secretary say` with timeout post_budget_s() = min(POST_TIMEOUT_S, time left), and POST_TIMEOUT_S is 60 (modules/runner/start-planner-run:85, :1242).
2. Why is 60 s too short? The say runs the claim gate, and gate time grows with the claims in the post. Posts with 6+ claims: n 1845, p50 48.5 s, p90 86.6 s, max 342.9 s; 540 of them (29%) took over 60 s (flow-claims.jsonl, all rows). flow-claims.jsonl does not name the poster, so the claim count of planner posts is not measured; a post of 3-8 items is likely in the 6+ group (my reading, not measured).
3. Why fixed? The budget assert (line 91) sums draft 1500 + revise 300 + 2 posts x 60 + 2 cards tries x 60 = 2040 s, which is TICK_BUDGET_S. A larger post slot must be taken from another step, so the slot stayed at 60.
4. Why does a timeout cost so much? Before #4100 (merged 09:49) the drafted items were lost. Since #4100 the next tick reposts the kept file, but through the same post_once with the same 60 s cap. A second timeout writes the mark again (line 979), so a slow draft would be reposted every tick and no new draft would be made. This loop has not run live yet: no planner-kept-post file existed at 11:00.

B. Ask cap
1. Why did the 10:49 draft time out? It asked for 9 items; the posted drafts before it cost 192-410 s per item.
2. Why did cap_ask (#4039) not lower the ask? It needs CHAIN_FLOOR_MIN_ROWS = 5 posted rows with item_s; there were 4.
3. Why only 4? item_s is a new field (#4039, merged 05:00), written only on posted rows (line 743). Post-timeout and refused rows had draft_s and keys but no item_s; 148 tick rows carry both draft_s and keys.
4. Why built that way? The cap reads a field that starts empty, not the fields already logged, so it is off until the field fills.

C. Draft cost (contributing): 200-400 s per item on a 170 KB feed. Feed size is covered by other cards; not in scope here.

## Why nothing caught it
- tests/runner/test_planner_draft_ask.py seeds 5 posted rows with item_s (posted(item_s, n=5)), so the warm-up gap never shows.
- tests/runner/test_planner_kept_draft.py reposts through a fast post; no case where the repost times out again.
- flow-claims.jsonl has no poster field, so planner posts cannot be told apart from other posts.
- Nothing compares the post timeout with the claim-gate seconds that flow-claims.jsonl already logs.
- Planner yield has no alarm of its own. The start facts show only the last tick result; LOW-SUPPLY fires once supply is already 0.

## Research
- AWS Builders' Library, "Timeouts, retries and backoff with jitter": choose the timeout from the downstream latency percentile that matches an acceptable false-timeout rate (their example: 0.1%, so p99.9). Our 60 s cuts 29% of 6+ claim posts. https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/
- Zalando engineering says the same: https://engineering.zalando.com/posts/2023/07/all-you-need-to-know-about-timeouts.html
- Adaptive-timeout libraries use a percentile times a safety factor, clamped to a minimum and maximum: https://jhonsferg.github.io/relay/features/adaptive-timeout/ , https://docs.erpc.cloud/config/failsafe/timeout
- IBM support: percentile metrics are meaningless at low sample counts. This argues for using all 148 logged rows, not a p90 of 4: https://www.ibm.com/support/pages/node/7258480
- Community opinion, Reddit r/devops (thin, 2 threads): set the deadline after any queue wait, and derive hedge thresholds from recent percentiles (Zanzibar). https://reddit.com/r/devops/comments/1x3wr26/go_worker_handling_bursty_largefile_transfers/ , https://reddit.com/r/devops/comments/1s4ttoa/reduced_p99_latency_by_74_in_go_learned_something/
- A "adaptive timeout github" search found libraries (above), but nothing that splits a batch job. Stack Exchange: no matching thread found.

## Options
Post:
- Raise POST_TIMEOUT_S to about 120: breaks the budget assert unless the draft slot shrinks, and the draft already times out.
- Give the post the time left in the run, less the reserve for the steps after it. One tick deadline is shared by its steps, instead of a fixed slot per step (chosen). Drafts capped by ASK_BUDGET 0.7 x 1500 s end by about 1050 s, which leaves several hundred seconds.
- A repost tick makes no draft, so its post gets the whole remaining budget. A second timeout of the same file drops the mark and logs repost-timeout, so it cannot loop (chosen).
- Post through the secretary outbox: removes the coupling, but decision 0184 keeps live posts until cut-over. Later.
- One say per item: more gate calls, more total time.

Cap:
- Seconds per item = draft_s / len(keys) over the newest rows that have both, any result (chosen): it works today, with 148 rows.
- A fixed prior until 5 rows exist: a guess that goes stale.

Alarm:
- A planner yield signal: posted share of the newest 12 ticks under 50% raises planner_starved pain (chosen, if the planner-starved sensor does not already cover it).

## Fix
Delegated as worker cards (part of #1728): (1) post deadline from time left, and the repost cannot loop; (2) cap_ask from draft_s and keys; (3) yield alarm. Each fix needs a test that fails without it (tools/run-mutation).
