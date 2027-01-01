# RCA: the manager skipped the Reddit check before a recommendation (#4689)
<!-- Index: RCA: manager skipped the Reddit check || #4689, part of #1728 -->
Topics: workers wiki-and-docs
Correction: 2026-12-31 15:13 CST
Prevents: dl-dae51c90 (Stop hook: no recommendation without a Reddit run), dl-6122401b (README names these lines)

Found: 2026-12-31 15:13 CST, by the user, direct chat. Part of #1728. Written by the manager (the RCA is the manager's part of a correction; the prevention builds are delegated).

## Symptom
At 15:11 CST the user asked whether a second or third manager would help. The manager ran 1 web search (vendor pages only) and was about to answer with "Reddit not yet checked, goes in the plan". User, direct chat 15:13:42 CST, verbatim: "why are you skipping reddit check?"

## Timeline
- 15:11 CST: question asked.
- 15:11-15:13 CST: 1 web search, no Reddit run.
- 15:13:42 CST: user correction.
- 15:16-15:22 CST: three more user messages widen the rule (wide net and count, deep dive per top idea, read comments and check suspicious users).
- 15:16 CST: kept check of enforcers (below).

## Cause chain (5 whys)
1. The manager put a fast answer ahead of global rule 7 (community check before any choice).
2. Why: it treated research as a later plan step, the "answer now, check later" habit the user forbade on 2026-12-19 (#1420).
3. Why that habit survived: nothing checks it. Kept check at 15:16 CST: "Enforced lines in reddit memory notes: none"; "hooks in settings.json naming reddit: 0".
4. Why no check: the rule lived only in CLAUDE.md text and memory notes. Under load, text loses to speed.
5. Why that design: principles were added as text first and enforcers were left for "where possible". The user asked for enforcers on 2026-12-28 (item 8454); this rule had none yet.

Also: the manager reached for the plain reddit skill, which its SKILL.md marks interactive-only. Unattended runs must use modules/agent-firewall/summarize-reddit-quarantined (decision 0033).

## Why tests missed it
No test or hook compares a recommendation reply with the research run in the same turn.

## Why nobody noticed sooner (missing alarm?)
No alarm. Only the user saw it. The correction gate (decision 0301) then held the manager's Stop hook until this page existed.

## Fix
None in this page. The answer to the user was redone with a Reddit run before the recommendation.

## Prevention
- dl-dae51c90: a manager Stop hook that blocks a recommendation turn that has a web search but no Reddit run.
- dl-c5bd3c3d: wide net and count of recurring ideas (memory reddit-read-comments).
- dl-4e35dc88: deep dive per top idea, with rule 6 supply-chain fields; subagents only with gates.
- dl-e67f5515: read comment threads; check a suspicious commenter's history.
- dl-6122401b (card #4689): wiki/rca/README.md names the "Correction:" and "Prevents:" lines, with a test.
