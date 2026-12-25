# Plan: replies shadow throughput, sample or draft more (#3006)
<!-- Index: Replies shadow throughput plan || options and effect on the 20-item and 24 h floor, part of #1728 -->
Topics: workers testing

Status: proposed 2026-12-25. Part of #1728. Decision: [0214](../decisions/0214-replies-shadow-throughput.md). No code in this card.

## Problem
The shadow tick runs every 5 min and drafts at most `PHASE5_DRAFT_MAX` (default 1) item per tick, newest first (`draft_order`, `shadow_tick.py`). An item with no draft 30 min after it arrived gets a `missing` row if the manager acted on it (`MISSING_AFTER`, `replies_shadow.py`), and that row is posted once: the journal key `shadow-row-ID` is taken, so a later draft is a dropped repeat (lesson 2691). So the 90% `match` bar of [decision 0206](../decisions/0206-phase5-agreement-bars.md) fails on `missing`, not on bad drafts.

Capacity today: 6 ticks per 30 min = 6 drafts per window, 12 per hour, at most 288 per day. Newest first makes it worse: a burst of 7 items leaves the oldest one starved for ever, even when the average rate is low. I have no measured arrival rate on this clone; step 1 below measures it.

## What the research says
Community and vendor opinion, not official docs, and not Reddit (my tools cannot reach it; the router can be asked, see the PR):
- Cheap checks on all items, the costly LLM judge on a sample (5-20%): [Arize/Amplitude/MLflow guidance in a search summary](https://amplitude.com/explore/analytics/what-is-an-online-eval), [tianpan.co](https://tianpan.co/blog/2026/04/19/shadow-traffic-ai-systems-production-replay). Here the costly part is the draft itself, not the judge, so this transfers only in part.
- A sample must not depend on the item's content, or the result is biased ([Statsig](https://statsig.com/perspectives/shadow-deployment-comparison)). Newest-first is such a bias: it is time-dependent, not random.
- Full coverage is argued by [Splunk](https://www.splunk.com/en_us/blog/artificial-intelligence/the-tokenomics-of-trust.html), a vendor selling a cheap judge: weak evidence. HN was not used.
- Stack Exchange: a search found no relevant thread. Existing projects ("topic + github"): MLflow, Langfuse and LangSmith have per-scorer sampling rates; they are hosted trace tools, too big to adopt for one tick. None is proposed (rule 6 not triggered).

## Options
Each is judged on cost, on the 0206 floor (20 compared items or 24 h, whichever is later) and on whether the 0206 counting changes.

- A. Fixed sample (hash of item id, e.g. 1 in 2). Cost: down. Floor: needs N x rate >= 20 sampled items; at low volume the 24 h floor lasts longer. Counting changes (unsampled items get no row), so 0206 must be superseded. Gain: no content bias, cost capped. Risk: fewer data points, more days to a verdict.
- B. More drafts per tick: `PHASE5_DRAFT_MAX=2` (env only, already supported; the timing sum 2 x 390 s = 780 s is under the unit's 900 s, tests/phase5/test_shadow_timeouts.py). Capacity 576 per day. Cost: up to 2x drafts, each at most the role budget ($1 cap, `secretary.json`); real cost per draft is not measured here. Floor: unchanged, counting unchanged. 3 or more per tick breaks the 900 s unit limit: not possible without a longer unit timeout.
- C. Longer missing window (30 min -> 2 h). Cost: none. Counting unchanged. Floor: a row is made 2 h later, so the 24 h verdict is ready 2 h later (26 h). The 24 h item read window (`WINDOW`) bounds it: stay far under 24 h. It does not add capacity; it lets a burst drain. Needs a code change in `replies_shadow.py` and the plan page text "30 min".
- D. Oldest first (instead of newest first) within the window. Cost: none. Counting unchanged. Stops starvation of the oldest item of a burst; with C the items about to turn `missing` are drafted first. Code change in `draft_order` (its tests assert newest first).

## Choice (see the decision record)
B + C + D, not A. A is the fallback if `missing` stays over 10% after 3 days of B + C + D.

## Phases
1. Measure: count compared items per day and the cost of one draft from the ledger and the claude run log (no code, a report). Measured (#3070): last 24 h 475 rows (missing 314, differs 71, match 37, extra 31, unsafe 22); draft timeouts in 24 h: 65.
2. Replaced by [decision 0223](../decisions/0223-replies-shadow-sample.md) (fixed sample, #3070); not done. Was: Config (only if step 1 finds no cost or RAM reason against it, #2751): `PHASE5_DRAFT_MAX=2` in the tick's env file (a manager step on the host; deploy, so it needs a tap).
3. Code: `MISSING_AFTER` 2 h, oldest first in `draft_order`, with tests and a mutation; update the plan text and the howto.
4. Re-read after 3 days: share of `missing`. Over 10%: write the sampling decision that supersedes 0206's counting.

## Review notes and answers
A fresh subagent reviewed the first draft. Each note, and what changed:
1. A `missing` row exists only when the old side acted (`compare`, replies_shadow.py). Fixed in Problem: the bar fails on items the manager handled and the tick did not draft. Items the manager never acts on get no row and do not count.
2. Oldest first would spend drafts on dead items (no manager action, a candidate for the full 24 h `WINDOW`). Option D is now: oldest first among items where the old side acted (`shadow.read_old` has a kind); the rest are drafted after them. Step 3 must test this.
3. `MISSING_AFTER` also delays rows for drafted items the manager has not acted on ("wait" branch). So C delays every row type, not only `missing`. "Counting unchanged" now means: same set of items and classes, later timing.
4. The 26 h figure was unsupported. Correct: the floor is 20 items or 24 h, whichever is later. C moves the verdict by up to 2 h only if the 24 h arm binds; if the 20-item arm binds it moves by the time to reach 20 rows. Step 1 measures which arm binds.
5. More drafts do not add rows: a missed item already becomes a `missing` row. B, C and D change the class mix (fewer `missing`, more `match`/`differs`) and so the 90% result, not the 20-item count. A (sampling) would reduce the count. Stated in the decision.
6. Timing: the claim check runs in `shadow.run` after the draft loop (300 s per uncached draft). The draft tool already checks claims (120 s), which caches the verdict, so a normal tick stays inside 780 s; a cache miss is not proven. Step 3 must check the sum with test_shadow_timeouts.py before B is deployed.
7. The code comment says DRAFT_MAX was 2 before #2751 and was lowered. Step 1 must read #2751 and its reason first; if it was a cost or RAM reason, B stops until that is answered. I could not read the card (board repo is private to workers).
8. The RAM floor (700 MB) ends drafting for a tick. Step 1 also counts `draft skipped: free RAM` lines; if they are frequent, B gains nothing.
9. 288 and 576 per day are ceilings: failed tries use budget and an item gets at most 2 tries (MAX_TRIES).
10. Step 3 files: tests/phase5/test_shadow_draft_order.py (order), tests/phase5/test_replies_shadow.py (MISSING_AFTER), the "30 min" text in the replies_shadow.py docstring and in rebuild-phase-5.md. The howto does not mention 30 min; it needs only the new DRAFT_MAX advice.

Sources: #3006, #1728, decision 0206, lesson 2691, modules/phase5/shadow_tick.py, modules/phase5/replies_shadow.py, wiki/howto/run-the-replies-shadow.md; links above (searches 2026-12-25; Reddit not checked).
