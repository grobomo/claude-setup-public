# 0041: one "Queued" column on the board
<!-- Index: 0041: one Queued column (Inbox + Next) -->

Status: accepted 2026-12-10 (user on claude-comms#141:
"Maybe we can simplify and merge next and backlog too?",
"inbox can be removed and merged with backlog too",
"Just call the section "queued"").
Changes the status list of 0017.

## Context
The board had Inbox (new cards), Next (queued work) and
Backlog (no status, someday). The user found three to-do
columns confusing; the difference was only Claude's triage.

## Options
1. Merge all three into "Queued", ordered by priority.
2. Keep the board, merge only in the app view.
3. Keep as is.

## Choice
Option 1. Someday ideas stay in Queued with priority P4,
so nothing is lost; the order carries what the columns did.

## Consequences
- Old names (Inbox, Next, Backlog, no status) stay as
  aliases in tools/board, so old notes still work.
- New issues with no status count as Queued.
- The Status field keeps option IDs when edited (GraphQL:
  an option's `id` "preserve[s] the option's identity
  during updates"), so no card loses its status.
