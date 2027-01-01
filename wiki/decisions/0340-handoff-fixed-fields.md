# 0340: the session handoff has four fixed fields
<!-- Index: 0340 Handoff has four fixed fields || #4832, part of #1728 -->
Topics: workers

Status: accepted.

## Context
User ask (#4832): the session handoff should "pick up exactly where you left off". The old handoff was free text Claude wrote by hand before a restart; after an auto-compaction nothing was written, and SESSION FACTS showed the routine loop before anything about the task in flight.

## Options
1. Keep free text, remind Claude harder. Fails when the session is compacted or killed: no one writes it.
2. Summarise the transcript with a model call. Costs tokens at the worst moment and can invent a "next step".
3. Four fixed fields, taken mechanically from session state at compaction (PreCompact hook), refused when any is empty. Chosen.

## Choice
`precompact-save-state.py` writes `handoff-fields.md` with: `current task` (the task line), `open ask` (newest real user message, verbatim, with its time), `last finding` (newest Claude text, and the newest file path it touched; refused if no path), `next command` (newest Bash command, exact). `modules/runner/handoff_schema.py` owns the field list and `handoff_problems()`. An incomplete set is not written (the reason goes to `handoff-fields.log`), and `show-session-facts.sh` shows the block "RESUME HERE" right after the Mode line, above the watch list and the routine loop, only if `handoff_schema.py --check` passes. The watch list was already printed first (#4747); it now follows the resume block.

## Why
Mechanical fields cannot be forgotten and cannot be invented. A refused handoff is better than a vague one: the old behaviour (facts without it) is the fallback. Known limit: "open" means newest user message; we do not detect that it was already answered. The block carries its write time so a stale one is visible. The restart path (HANDOFF-EXPECTED) keeps its free-text handoff.md; writing the same four fields at restart is a follow-up.

## Research (rule 7)
No Reddit or web access from a worker run; Reddit was asked via the broker (see the PR). Claude Code hook docs (code.claude.com/docs/en/hooks, PreCompact and SessionStart) give the hook input and that SessionStart stdout is added to context.
