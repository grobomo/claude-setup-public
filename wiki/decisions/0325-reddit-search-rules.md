# Decision 0325: Reddit broker search rules are explicit
<!-- Index: Decision 0325: Reddit broker search rules || sort relevance, 3 threads, 25 comments, depth 2 (#4601) -->
Topics: security

Status: accepted (part of #1728; user question 2026-12-30). Adds to decision 0033.

## Context
The router sends only "search SUB TEXT". The reader defaults then apply: sort new, time year, 25 results, and 30 top-level comments with reply depth 4 per thread (RCA 0141). Sorted by new, the top 3 threads can be off-topic.

## Options
1. Sort relevance (Reddit's own ranking of the query match).
2. Sort top (most upvoted in the time window): popular, but a title that does not match the query can still rank high.
3. Keep new.
4. Rank the hits with a web search (site:reddit.com) first: more requests and a second, unquarantined source.

## Choice
Option 1, set in modules/agent-firewall/summarize-reddit-quarantined, not in the router (the router stays unchanged): search with --sort relevance --time year --limit 25; open the top 3 threads that have comments; per thread read the top 25 top-level comments and 2 reply levels (--limit 25 --depth 2). A --sort, --time or --limit on the command line still wins. The first summary line says which rules ran.

## Why
Relevance puts the query match first; year keeps advice current. The reader already keeps the 10 s gap, so 1 search plus 3 thread reads stays at 4 requests. Depth 2 and 25 comments keep each thread inside its share of the 60000 chars (RAW_MAX) so no thread crowds out the others. Option 4 is left for later: it adds a second outside source, and the broker is meant to stay one quarantined path.

## Research
What was checked, and what it showed (2026-12-31, #4601):

- Reddit via the broker, sort new (PR 4105,
  router run, query "best way to search
  Reddit ... sort relevance or top"): the 3
  threads read were Windows 2016 upgrades,
  Chrome history sync and an AI rant, all
  off-topic. Listing scores did not track
  relevance (top item 656 points, off-topic).
  This is the evidence for relevance over new
  and against top: popularity is not match.
- The same run: thread 1 had 91 comments,
  thread 3 had 25. The summary used mostly
  the first replies and their scores, so the
  top 25 top-level comments hold the signal.
  Depth 2 keeps the answer to a comment and
  its direct replies. Arithmetic: 60000 chars
  / (listing + 3 threads) is about 15000
  chars a thread, which 25 comments at depth
  2 fill without crowding out the others.
- Stack Exchange (api.stackexchange.com) and
  the Reddit API docs (reddit.com/dev/api) were
  not reachable from the worker host, so
  Reddit's own text on sort=relevance and
  depth is NOT quoted here. A GitHub issue
  search for reddit search sort relevance top
  found 5 hits, none with a sort comparison.
- Not proven: that 25 comments and depth 2 are
  the best numbers. They are budget choices.
  The first live run after merge, which prints
  the "Search rules:" line, is the check.
