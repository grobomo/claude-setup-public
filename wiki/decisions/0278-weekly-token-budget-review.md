# 0278: Weekly token budget review is our own small job, not an installed analyzer (#4008)
<!-- Index: 0278 Weekly token budget review: own job on local logs, no third-party analyzer -->
Topics: workers

Context: the user wants the weekly token budget used fully and wisely (part of #1728). Nothing reviewed where tokens go.

Options:
1. Install an existing analyzer (ccusage, claude-usage-analyzer, cc-token-usage, found by a web search on GitHub 2026-12-29). Not vetted (rule 6) and none files cards; they report totals, we need waste signs tied to our hooks and posts.
2. Own clock job reading `~/.claude/projects/*/*.jsonl` (usage fields) and usage-limits.csv, as weekly-refactor-review does.

Choice: option 2. No new dependency, no supply-chain review; reuses the same log format as report-claude-usage.py. Runs Mondays; files at most 3 cards, biggest measured saving first. Waste signs: repeat_call, hook_block, refused_post, idle_poll. Saving = tokens of the replies that made the extra calls (a measure, not a forecast).

Community opinion (not official docs; Reddit not reachable, Stack Exchange had no hits, blogs only): diagnose with /usage first, cut unused MCP servers, start fresh sessions, push verbose work to subagents, but parallel subagents can burn a week fast. Anthropic's costs page: code.claude.com/docs/en/costs. These match our signs: repeats and long polls are context waste.

Undo: delete the three job files. Reddit: asked via broker (none needed for the decision).
