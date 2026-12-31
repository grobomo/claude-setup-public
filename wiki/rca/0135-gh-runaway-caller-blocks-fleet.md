# RCA: one gh caller made 774 calls in one minute and its limit hit blocks the fleet
<!-- Index: RCA: one gh caller made 774 calls in one minute and its limit hit blocks the fleet || #4586 -->

## Symptom
calls.tsv on the host (11934 rows, read 2026-12-31) has one minute with 774 gh calls from one caller (logged as "0", a mis-named caller). The busiest minute of every normal caller is far lower: collect-planner-feeds 112, fix-home-paths-in-pr-reviews 71, route-cards-to-workers 61, read-card 54, board 24, secretary 22. A burst like that earns a secondary-limit answer, and tools/gh_limit.py then writes the shared blocked-until mark that every tool honors (#669, #1588), so the router, board and secretary wait for the one runaway.

## Timeline
Measured from calls.tsv during #4586 (planner draft dl-661851d0, part of #1728). The exact hour of the burst was not traced; the gap it shows is the point.

## Cause chain (5 whys)
1. Why did every caller stop? The secondary hit wrote blocked-until, a host-wide mark.
2. Why host-wide? GitHub limits the account, so after a hit everyone must back off (#669).
3. Why was there a hit? One caller sent 774 calls in a minute, about 7x the busiest normal caller.
4. Why could it? gh_limit.run() and the gh shim only reacted to GitHub's answer; nothing limited a caller before its calls went out.
5. Why no such limit? The design (#669, #1588) treated the fleet as one client; it had no idea of a fair share per caller.

## Why tests missed it
tests/test_gh_limit.sh covers what happens after a limit answer (block, sleep, retry), not the call rate that causes one.

## Why nobody noticed sooner (missing alarm?)
tools/gh-limit-check --top and --by-parent show the top callers, and #3601 saves them on a primary hit, but only after the harm; there was no signal of a caller over its normal rate.

## Fix
#4586: pace(caller) in tools/gh_limit.py, a token bucket per caller (state in GH_LIMIT_DIR/pace/CALLER, under flock). GH_LIMIT_CALLER_PER_MIN tokens a minute (default 150, above the busiest normal minute 112; 0 turns it off), at most one minute of tokens held. A call with no token sleeps until its token if that is at most GH_LIMIT_MAX_SLEEP, else fails rc 75 at once. run() and tools/gh-shim/gh call it before a call goes out. Each paced call writes a "paced" row to hits.tsv; gh-limit-check --top shows "paced N" and its plain check does not count paced rows as GitHub hits. Chosen over a lower shared budget: the other callers keep their pace while one waits.

## Prevention
tests/test_gh_limit_pacing.sh: 300 calls of one caller in a minute, 150 paced; a second caller not slowed; budget 0 paces nothing; it fails if run() skips pace(). A caller name like "0" (seen above) still shares a bucket with any other mis-named caller; fixing caller naming is separate work.
