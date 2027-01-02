# RCA: Reddit broker searches sorted by new because no rule set the sort
<!-- Index: RCA: Reddit broker searches sorted by new || #4601 -->

## Symptom
The router asked the Reddit broker for a search with only "search SUB TEXT" (tools/route-cards-to-workers). The reader then used its own defaults: sort new, time year, 25 results. The top 3 threads of a list sorted by date are the newest posts that match a word, not the most relevant, so a worker could get off-topic threads. The user asked (2026-12-30, part of #1728) whether the broker has rules to search Reddit properly.

## Timeline
- #43 and decision 0007: the wrapper and the reader were built; the skill text told interactive sessions to pick the sort.
- Decision 0033 and the quarantined summarizer: unattended runs call it with no sort, so the reader default applied.
- #3548 and #4601: the user's question showed no page named the sort, thread count or comment depth.

## Cause chain (5 whys)
1. Threads were off-topic: the list was sorted by new.
2. It was sorted by new: nobody passed --sort, so the reader default won.
3. Nobody passed it: the summarizer forwarded the caller's words as they came, and the router sends only "search SUB TEXT".
4. No page said who owns the sort, thread count and comment depth: the rules lived in the reader and in the skill text for interactive use only.
5. No test pinned the arguments the reader receives: the tests used a fake reader and checked the summary, not the call.

## Why tests missed it
Tests checked what the summarizer prints and which threads it opens, but never the flags passed to the reader.

## Why nobody noticed sooner (missing alarm?)
A bad sort gives a plausible summary, not an error. Only the user's question exposed it. No alarm can tell relevant from off-topic text cheaply.

## Fix
modules/agent-firewall/summarize-reddit-quarantined passes the rules itself (decision 0325) and prints which rules ran as the first summary line. Tests pin each flag.

## Prevention
The test fails if the search call lacks --sort relevance (mutation checked). wiki/howto/reddit-broker-search-rules.md names each rule and the code that enforces it.
