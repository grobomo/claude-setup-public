# Reddit broker search rules (#4601)
<!-- Index: Reddit broker search rules || which rule, which code enforces it -->

How an unattended run searches Reddit (decision 0325, RCA 0141). The caller only says "search SUB TEXT"; modules/agent-firewall/summarize-reddit-quarantined adds the rest.

Rules and what enforces them:

- Sort: relevance.
  Code: SEARCH_RULES.
- Time window: year.
  Code: SEARCH_RULES.
- Listing size: 25 results.
  Code: SEARCH_RULES.
- Threads opened: top 3 that have
  comments (0-comment ones skipped).
  Code: THREADS, thread_urls().
- Comments per thread: top 25
  top-level.
  Code: POST_RULES.
- Reply depth: 2 levels.
  Code: POST_RULES.
- Text budget: 60000 chars, split
  evenly between threads.
  Code: RAW_MAX.
- Requests: 10 s gap, stop on the
  first block.
  Code: tools/reddit wrapper.

A --sort, --time or --limit on the command line replaces the default. The first line of every search summary starts with "Search rules:" and shows the values that ran, so a PR comment shows the sort.

Tests: modules/agent-firewall/tests/test_summarize_reddit_quarantined.sh ("rules:" checks). Not done: ranking threads with a web search (site:reddit.com) first; see decision 0325.
