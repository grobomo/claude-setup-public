# 0036: compact Claude's context at 120k tokens
<!-- Index: 0036: compact context at 120k tokens -->

Status: accepted 2026-12-10 CST (Claude; the user put me in
charge of approach decisions, 2026-12-06). Easy to undo.

## Context
Each reply re-reads the whole context (#72). Before the trial a
reply read 158-196k tokens (12-06 to 12-08). Claude Code compacts
the context when it reaches `CLAUDE_CODE_AUTO_COMPACT_WINDOW`
(source: https://code.claude.com/docs/en/env-vars).

## Options
1. Keep the default window (~200k).
2. 120k window (chosen). Trial 12-08 20:25 to 12-10.
3. 100k (the documented minimum): more compactions; each one
   re-reads everything once, so not tried.

## Result (wiki/usage.md table, report-claude-usage.py)
| Day   | k/rep |
|-------|-------|
| 12-07 | 196   |
| 12-08 | 158   |
| 12-09 | 65    |
| 12-10 | 59 (partial day) |

About 65% less per reply. Not all from this setting: fresh
sessions with a handoff (#78) started the same week. Quality was
not measured directly; the 6-hourly GitHub reviews found no
redo or complaint issues.

## Choice
Keep 120k. Scripted: modules/claude/usage/
set-claude-token-saving-env.sh (refuses to change a different
value unless FORCE=1).

## Undo
Remove the key from `env` in ~/.claude/settings.json (backup:
settings.json.bak-token-env).
