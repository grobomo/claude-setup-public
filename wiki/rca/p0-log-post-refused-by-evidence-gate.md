# RCA: the P0 action log post was refused by the evidence gate on every run (#4664)
<!-- Index: RCA: P0 log post refused by the evidence gate || fixed in #4664, part of #1728 -->

Found: 2026-12-31, planner draft dl-5db58a98. Part of #1728. Follows lesson 4340.

## Symptom
Job post-p0-action-log (tools/log-p0-action --post, every 15 min) was refused on every run: "states a result ... but has no Evidence: or Sources: part". 12 rows sat in p0-actions.tsv, p0-actions.posted was never written, and no automatic row reached the log card (#4455).

## 5 whys
1. Why no post? secretary say runs the evidence gate (#1607); the body had counts and words like "fixed" but no Evidence: part.
2. Why no Evidence: part? The body was a table of the rows only (#4498).
3. Why did the test not show it? The test stubs POST_CMD, so the gate never ran (lesson 4340).
4. Why did nobody notice for days? A failed post only wrote to the journal and exited 0.
5. Why was the gate not considered? The job was written as plain text output, not as a post by a gated poster.

## Options
Reddit: not asked (internal). A: exempt the job from the gate (weakens the gate for one caller). B: Evidence list from the rows plus a test through the real gate, plus pain after N refused posts (chosen).

## Fix
- The body ends with Evidence: the log card and each #N a row names (OWNER/REPO#N, repo from P0_LOG_REPO).
- tests/test_log_p0_action.sh runs the real claim_gate.check on a real --post body; the old body (no Evidence) fails it.
- 3 refused posts in a row (P0_FAIL_LIMIT) raise one pain signal (bad_post); a good post resets the count.
