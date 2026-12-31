# Decision 0322: "the manager" is the one role word in user-facing text
<!-- Index: Decision 0322: the manager as role word || supersedes 0273 for app text (#4520) -->
Topics: comms-app

Status: accepted (user chat 2026-12-29, part of #1728). Supersedes 0273 for user-facing text.

## Context
Decision 0273 named two roles: the secretary (the queue) and the manager (who acts). The app text still said "Claude" (#4520). The user, 2026-12-29: "Maybe just say manager since that's where secretary will deliver it. Users don't care about how it gets there they just want to know who will handle it".

## Options
1. Keep 0273: "the manager's secretary" in user-facing text.
2. Only "the manager" in user-facing text; "secretary" stays in internal docs and tool names.

## Choice
Option 2. The receptionist prompt, buttons, messages and recent.md headings say "the manager" for who handles a request; status lines are per "worker". Product and model names (Claude Code, Claude Opus), the app name "Claude todo" and worker names (claude2...) stay. tests/claude-role-allowlist.txt is empty, so tests/test_no_claude_role_in_ui.sh guards every line.

## Why
The user cares who handles a request, not how it travels. One word is shorter on a phone.
