# 0042: how claude2 does real work and is tracked
<!-- Index: 0042: claude2 works in a clone, sends PRs; Agent field on the board -->

Status: accepted 2026-12-11 (user on claude-comms#107: "Just need to be able to track who is doing what, will need separate status lines to track each claude agent", "Use whatever system you think is best but document decision"). Plan: [claude2-real-work](../plans/claude2-real-work.md).

## Context
claude2 (decision 0040) should take real cards. The user asked for a way to see who does what, separate status lines, and asked about a new repo or git worktrees.

## Options
1. New issue repo and board for claude2.
2. Same board, an "Agent" field per card; claude2 works in a git worktree of claude's folder.
3. Same board, an "Agent" field per card; claude2 works in its own clone and sends pull requests; claude reviews and ships.

## Choice
Option 3.
- One board keeps the user in one place; a saved view filters by agent.
- A worktree shares claude's `.git` folder, which claude2 cannot read (separate Linux users, 0040). A clone gives the same isolation without opening permissions.
- Pull requests are never merged on GitHub: `tools/ship` replaces main's whole tree with claude's folder (tools/push-folder-to-github.py), so a merge would be wiped. claude applies the diff and ships, so all code passes one gate (tests, privacy scan, CI).

## Consequences
- claude2 needs a GitHub token limited to claude-setup-public (contents, pull requests). The user creates it (secret).
- Status lines are already separate (CLAUDE_STATUS_DIRS).
- Undo: delete the clone and token, remove the field.
