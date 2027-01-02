# 0341: the session handoff has four fixed fields
<!-- Index: 0341 Handoff has four fixed fields || #4832, part of #1728 -->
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

Reddit (r/ClaudeCode, one thread, 21 comments; the author's own numbers, small samples, so signals and not proof):
- A hook is more reliable than an instruction in CLAUDE.md: the author reports a CLAUDE.md-only note worked 1/6 times against 8/8 and 16/16 with hooks. This supports option 3 (mechanical, in a hook).
- Commenters ask for a save on PreCompact and SessionEnd as well as Stop. We use PreCompact, which also covers the case where a Stop hook is in cooldown when compaction hits. SessionEnd is not used yet.
- Restore at SessionStart scoped to compact or clear, so a plain "hi" prints nothing. Our block is shown by SESSION FACTS on every start and carries its write time; scoping it is an open idea.
- Stamp the note with the commit (`git rev-list STAMP..HEAD | wc -l` tells a stale note from a fresh one). Not done; our write time is the weaker substitute.
- Warning: one open next step per project lets parallel sessions overwrite each other. Our file is per session state directory; not tested with two sessions at once.
