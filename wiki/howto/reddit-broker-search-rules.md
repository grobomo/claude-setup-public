# Reddit broker search rules (#4601)
<!-- Index: Reddit broker search rules || which rule, which code enforces it -->

How an unattended run searches Reddit (decision 0325, RCA 0141). The caller only says "search SUB TEXT"; modules/agent-firewall/summarize-reddit-quarantined adds the rest.

| Rule | Value | Enforced by |
|---|---|---|
| Sort | relevance | SEARCH_RULES in summarize-reddit-quarantined |
| Time window | year | SEARCH_RULES |
| Listing size | 25 results | SEARCH_RULES |
| Threads opened | top 3 with comments (0 comments skipped) | THREADS, thread_urls() |
| Comments per thread | top 25 top-level | POST_RULES |
| Reply depth | 2 levels | POST_RULES |
| Text budget | 60000 chars, split evenly | RAW_MAX |
| Requests | 10 s gap, stop on first block | tools/reddit wrapper |

A --sort, --time or --limit on the command line replaces the default. The first line of every search summary starts with "Search rules:" and shows the values that ran, so a PR comment shows the sort.

Tests: modules/agent-firewall/tests/test_summarize_reddit_quarantined.sh ("rules:" checks). Not done: ranking threads with a web search (site:reddit.com) first; see decision 0325.
