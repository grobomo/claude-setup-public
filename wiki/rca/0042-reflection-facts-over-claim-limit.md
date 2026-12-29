# 0042: the daily reflection facts-only fallback goes over the claim limit
<!-- Index: RCA 0042: facts-only reflection post over the claim limit || one post per fact list; now chunks under MAX_CLAIMS (#4077) -->

Found: 2026-12-29, planner draft dl-359d22b3, card #4077 (part of #1728).

## Symptom
When the gate refuses the prose of a daily reflection, facts_only() in modules/claude/daily-reflection/post-daily-reflection.py posts every line of facts.md as one bullet in one post. tools/check-claims refuses a reply with more than MAX_CLAIMS (15) claims ("N claims, the limit is 15: split the reply"). A day with more than 14 fact lines (the intro line is one claim) so gets no post at all, only the #629 alert.

## Cause chain
1. Why was the fallback refused? It had one bullet per fact line plus the intro: 15 or more claims.
2. Why one post? #2120 wrote the fallback for the usual short day; the prose path already splits in halves for the same refusal (#2112), but the fallback was written as a last resort and never got that.
3. Why did nobody see it? Tests used 1-2 fact lines. No test had a list near the limit.
4. Why was the limit not in the test? It is a constant inside tools/check-claims, and nothing tied the poster to it.
5. Why does a refused fallback matter? It is the last path: the day's facts are lost for the log issue.

## Prose cite of a line in the bundle: "evidence not found" (not reproduced)
The model-checked prose path cites an Evidence entry for a claim; a cite of a single line inside the kept bundle came back as "evidence not found". I could not run the model gate here, so the exact mechanism is unproven. #2406 already moved the fallback to whole-line copies, which the gate proves without a model (#2101), and that is why the fallback is the safe path.

## Choice
facts_only() splits the lines into chunks of MAX_CLAIMS-1, read from tools/check-claims by claim_limit() (one source, no copy). Each chunk is one secretary say with the same kept bundle; later chunks are headed "facts part N of M". Chunks already posted are written to DIR/facts-chunks-posted, so a refused chunk leaves only the rest for the next run. The alert and facts_posted come after the last chunk. Tests: tests/test_post_daily_reflection.sh, four #4077 cases; a mutation to one chunk fails three.

## Unknown
Whether the gate counts one claim per bullet was not run (needs the model). The chunk size assumes it does; the intro line is counted as one.
