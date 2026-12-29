# Decision 0273: the manager's secretary, not "Claude", as a role
<!-- Index: Decision 0273: secretary naming || say "the manager's secretary", not "Claude", for a role (#3988) -->
Topics: comms-app

Status: accepted (user chat, part of #1728)

## Context
Text in the app and wiki used "Claude" for whoever acts ("Send to Claude", "queue the chat for Claude"). Claude is a product and model family, not a role.

## Options
1. Keep "Claude" as the role word.
2. Name the roles: the secretary is the queue that hands items to the manager; the manager is who acts.

## Choice
Option 2. Product and model names stay (Claude Code, Claude Opus). Live wiki pages (howto, top-level) are fixed; decisions, lessons and rca keep their old words (history).

## Why
One word per role; a reader sees who does what. The comms-app text (receptionist prompt, "Send to Claude" button) is a later card after #3978 merges. Until then tests/claude-role-allowlist.txt lists the known cases; tests/test_no_claude_role_in_ui.sh fails on any new one. The later card empties the list.
