# RCA: Manager answered a research question without the Reddit check
<!-- Index: RCA: Reddit check skipped (user correction 15:13 CST) || #4689 -->

Correction: 2026-12-31 15:13 CST
Prevents: dl-dae51c90
Found: 2026-12-31 by the user (direct chat), issue #4689, part of #1728.

## Symptom
At 15:11 CST the user asked about a second manager. The manager ran one web
search (vendor pages) and was about to answer with "Reddit not yet checked,
goes in the plan". At 15:13:42 CST the user wrote, verbatim: "why are you
skipping reddit check?"

## Timeline
- 15:11 question; 15:13 correction; 15:16 kept check found no enforcement;
  15:16-15:22 chats produced the wider-net rules dl-c5bd3c3d, dl-4e35dc88,
  dl-e67f5515.

## Cause chain (5 whys)
1. It put a fast answer ahead of global rule 7 (research includes Reddit).
2. It treated research as a later plan step: the "answer now, check later"
   habit the user forbade (#1420).
3. Nothing checks it. Kept check at 15:16 CST: "Enforced lines in reddit
   memory notes: none"; "hooks in settings.json naming reddit: 0".
4. The rule lived only in CLAUDE.md text, which loses to speed under load.
5. Also: the manager used the plain reddit skill, which its SKILL.md marks
   interactive-only; unattended runs use
   modules/agent-firewall/summarize-reddit-quarantined (decision 0033).

## Why tests missed it
No test or hook compares a recommendation reply with the research run in
the same turn.

## Why nobody noticed sooner (missing alarm?)
Only the user noticed. No alarm exists for "web search without Reddit run".

## Fix
This page closes the correction case (#4370, user-corrections.py) and
wiki/rca/README.md now names the two closing lines (test:
tests/test_rca_readme_closing_lines.sh).

## Prevention
- dl-dae51c90: a manager Stop hook that blocks a recommendation turn with a
  web search but no Reddit run (delegated, not done here).
- Wider-net rules: dl-c5bd3c3d, dl-4e35dc88, dl-e67f5515.
