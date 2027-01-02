# Plan: research agent (#5051)
<!-- Index: Plan: research agent (#5051) || one background agent runs the rule 7 loop, returns a 4 KB cited file -->

Status: built in one PR (decision 0355). Part of #4834. User, direct chat 2027-01-01: "we should build a research agent that does reddit and web searches for you in background, according to research best practices"; "the more you can outsource to agents the less quickly your context will fill".

## Problem
The manager runs rule 7 by hand: one subreddit, no Stack Exchange, repeated web searches in its own context. The reddit skill forks a Sonnet agent, but only for Reddit, and the manager still stitches the rest together.

## Sources read
- anthropic.com/engineering/multi-agent-research-system: an orchestrator plans, starts parallel search subagents with narrow tasks, goes wide first then narrow, and a citation pass checks each claim has a source. Cost is high, so it pays on breadth-first questions (this one).
- Global rule 7, the reddit skill (`modules/claude/research/skills/reddit`), decision 0007 (polite wrapper, stop on block), decision 0033 (unattended runs use the quarantined reader).

## Design
1. Skill `research` (`modules/claude/research/skills/research/SKILL.md.in`, rendered by `install-research.sh` next to `reddit`): `context: fork`, Sonnet, Agent allowed so it can start four lane subagents in parallel: Reddit, Stack Exchange, official docs, topic + "github". Round 2 deep-dives new top projects on the rule 6 fields. Cap 2 rounds.
2. Gate `modules/claude/research/research-gate`: pure Python, checks the fixed file shape: at most 4096 bytes, at least 5 distinct Reddit thread links in Sources, comments read above 0, every tally row has a link and a count no higher than its distinct links (independent sources only), a "Not counted:" line (sellers, bots), a "Could not check:" line. A failing gate sends the agent into one more round, then it returns naming the gap.
3. `research-gate --keep SLUG` saves stdin as a kept file and gates it. Reason: the fork skill rule (#4093) denies Write, so the agent cannot save a file otherwise, and this keeps the save and the check in one step.
4. The reply is the path plus 3 lines, so the caller's context holds about 0.5 KB, not raw threads.
5. Stop hook: `skeptic_stop.py` treats a reply with a "Research file: PATH" line whose file passes the gate as carrying Checked/Dissent evidence. A failing or missing file keeps the old block.

## Not in this PR
- The manager memory and the SESSION FACTS line "research -> research agent, never by hand" (step 6): the memory lives outside the repo; the manager adds it.
- The live proof (one design question answered from the file only, manager tool output under 5 KB) needs a live Reddit session; run it after merge.
