# 0287: transcript retention, 7 days (#4150)
<!-- Index: 0287 transcript retention || cleanupPeriodDays 7 + gz prune -->

Topics: testing wiki-and-docs
Status: accepted

## Context
~/.claude/projects was 2.5G on the manager host, 1472 MB of it older than 2 days, with no cleanupPeriodDays set (part of #1728; disk RCA: part 2 card). Docs (settings-reference, cleanupPeriodDays): default 30, minimum 1, 0 fails validation; the sweep deletes .jsonl transcripts, subagent and tool-results dirs older than the period (claude-directory, "Cleaned up automatically"). A session unused longer than the period vanishes from /resume. The docs list no .jsonl.gz, so gzipped leftovers are not covered.
## Options
1. Keep default 30 days: disk keeps growing.
2. 7 days.
3. 1-2 days: breaks resuming across a weekend.
## Choice
cleanupPeriodDays = 7, written only when absent, by modules/claude/claude-user/set-transcript-retention.sh (called from prepare-claude-first-run.sh; there is no settings template file, that script writes settings.json). The same script deletes *.jsonl.gz under projects/ older than 7 days. TRANSCRIPT_DAYS overrides.
## Why
Resume needs recent sessions, and a week covers a weekend plus a slow day. Longer keeps old bulk for no use; shorter loses sessions. Worker handoffs live in the board and wiki, not transcripts. Undo: revert the PR, or set another value in settings.json (kept).
