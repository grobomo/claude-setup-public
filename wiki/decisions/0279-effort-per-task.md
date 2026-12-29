# 0279: pick worker effort per task by rule
<!-- Index: 0279: effort per task || proposed (#4012) -->
Topics: workers

Status: accepted 2026-12-29 (manager, on merge of PR 3615); was proposed 2026-12-29 (claude4, card #4012; manager accepts on merge). Keeps 0101: default stays low.

## Context
Request (item 8465): choose effort per task; can a running worker change its own? Today one ROUTE_EFFORT (0101).

## Research
Official (code.claude.com/docs/en/model-config, "Adjust effort level", "When a new effort level starts"):
- Order: CLAUDE_CODE_EFFORT_LEVEL env, then an in-session pick (/effort, /model), then --effort, then settings, then model default.
- /effort in a -p run applies to that session only. Max is session-only.
- Mid-session, a new level starts with the next message. Docs name one cost: a prompt cache miss on the next reply after a change (stated for the shortcut path; nothing is documented for other paths).
- Skills and subagents can carry their own effort for their run.
- User-level effortLevel is ignored for newest models.

Answer: a running `claude -p` worker has no next user message to carry a slash command, and its prompt is one turn. So it cannot reliably change its own level. Nothing documents a tool for it. Choose before launch with --effort (a restart costs a new session, losing context and cache). A worker needing more thought should flag, and the router retries at a higher level (fix_runs rule). I did not test a live switch (no live services here): unverified.

Community opinion (not official docs; no Reddit or Stack Exchange thread found, Reddit unreachable here): posts advise matching effort to the task, high on trivial work wastes tokens, low on hard work is shallow (mindstudio.ai/blog/claude-code-effort-levels-guide; dev.to/ayyazzafar/claude-code-just-got-smarter-the-effort-parameter-explained-4jlc; claude.com/blog/claude-model-and-effort-level-in-claude-code). Reddit: asked via broker.

## Options
1. Keep one fixed level (0101).
2. Rule function per task, chosen at launch (chosen).
3. Let the worker change itself: not supported, see above.

## Choice
tools/pick_effort.py, first match wins: label effort:LEVEL; fix_runs>=2 high; plan names a risky area (sudo, secret, token, migration, security, concurrency) high; fix_runs==1 medium; size>=300 lines medium; else low. Levels are read from EFFORTS in tools/route-start. Wiring: wiki/plans/effort-per-task.md.

## Undo
Revert; nothing calls it yet.
