# Plan: todo board sync (GitHub Projects or Trello)

Status: option B chosen (decision 0017, 23:14). Board created 23:25:
private Project #1 "claude-setup board", Status = Inbox | Now | Next |
Waiting on user | Done, card "Doing now" (issue #1). Open: question 3
(import scope), then hooks (start hook reads Inbox/Now; Stop hook
updates the "Doing now" title).

## Goal (user, 2026-12-06)
"easily monitor your current todo list" from the phone, like Trello.
Automatic: a service syncs todo files -> board, and new cards ->
todo items Claude works on and closes. No manual card upkeep.

## Research (rule 7)
Community opinion (Reddit, not official):
- r/ClaudeAI has many Claude kanban boards; the popular ones are
  desktop apps (ruled out: phone only) or self-hosted web apps.
  https://reddit.com/r/ClaudeAI/comments/1xzhada/plainboard_an_opensource_kanban_board_where/
  https://reddit.com/r/ClaudeAI/comments/1v3aky6/kanban_board_for_claude_code_no_paywalls_no_sign/
- r/trello: users angry about forced redesigns since Atlassian
  (125 pts): https://reddit.com/r/trello/comments/1m1wmjd/congratulations_trello_is_now_hot_garbage/
Existing projects (web search, NOT vetted, rule 6):
- todo.txt-trello, trellotodosync: todo.txt / other formats, old.
- github-project-todo-md (azu): markdown <-> GitHub Projects,
  last push 2022.
- Trello MCP servers (Composio, Smithery skill): Claude edits
  cards by hand = the "consciously updating" the user wants gone.
None fits as-is; the sync is small enough to write (~200 lines,
Python stdlib only = no new dependencies).
Official facts:
- Trello API: key + token; token scope read,write; expiration
  1hour/1day/30days/never; 100 requests / 10 s per token.
  https://developer.atlassian.com/cloud/trello/guides/rest-api/authorization/
  https://developer.atlassian.com/cloud/trello/guides/rest-api/rate-limits/
- Webhooks need a URL Trello can reach (HEAD -> 200). We have none,
  so poll instead: every 2 min = ~2 requests, far under the limit.
  https://developer.atlassian.com/cloud/trello/guides/rest-api/webhooks/

## Options
A. Trello two-way sync (user knows it; good phone app).
B. GitHub Issues + Projects: no new account or secret, fits the
   issue workflow (decision 0001); phone app support for Projects
   boards not verified. User would learn a new tool.
C. Private claude.ai page (artifact) showing the todo, refreshed on
   each push. Read-only; quick stopgap (an hour), could come first.

## Update 20:45: option B recommended
User: "i can see projects in my github phone app". So B needs no
new account, no new secret, no third party; issues are real cards
Claude can close; fits decision 0001. Needs the `project` token
scope (gh has: gist, read:org, repo, workflow; checked 20:45).
Design B (simplest: no two-way sync at all):
- GitHub issues ARE the todo. One Project board, columns
  Inbox | Now | Next | Waiting on user | Done (Status field).
- User adds a card (issue) in Inbox from the phone; Claude triages.
- Claude works from the board: start hook lists Now + Inbox
  (`gh project item-list`), closes the issue when done (with the
  commit/CI link as comment). Stop hook updates a pinned
  "Doing now" issue title.
- wiki/todo.md becomes a generated snapshot (timer, read-only), so
  the wiki still shows it; one-time import of today's items.
- User step: `gh auth refresh -s project` (device code, works on
  the phone browser).

## Design (option A, if Trello is chosen)
- Board "claude-setup" (private). Lists:
  Inbox (user adds) | Now | Next | Waiting on user | Done.
  todo.md sections (system/, hardening/...) become card labels.
- Source of truth: todo.md. Each item gets a hidden id at line end
  (`<!-- card:abc123 -->`, invisible when rendered) so renames and
  moves keep the link.
- Claude -> board: new/changed/ticked items create/update/move cards.
  "Waiting on user" = items starting "User:" or "Ask user:".
- User -> Claude: card in Inbox -> appended to todo.md "Inbox"
  section; user moves a card to Done -> item ticked; comments ->
  shown in the start hook. Claude triages Inbox at session start.
- One extra card "Doing now" (title = current task), updated by the
  Stop hook, so a glance says what Claude is on.
- Runs as a systemd user timer every 2 min; logs to journal; on any
  API error it skips (never deletes todo lines). Conflict: user's
  board edit wins for status, Claude's file wins for text; logged.
- Secrets: user creates the token (scope read,write) and pastes it
  into ~/.config/todo-board-sync/trello.env (chmod 600, untracked).
- Shareable (rule 8): script takes board/list names from config.

## Steps (CI between each)
1. User: answers below; creates Trello API key + token.
2. Tests with a fake Trello API (local HTTP stub), then sync
   board -> read-only (file to board). User checks on the phone.
3. Two-way (Inbox, Done), deliberate conflict tests.
4. "Doing now" card from the Stop hook. Decision record + README.

## Questions for the user
1. GitHub Projects (B, recommended), or Trello (A)?
2. B: OK to add the `project` scope to Claude's gh login? (A: a
   Trello token; better a separate free Trello account.)
3. Which items on the board: only "Now" + "Waiting on user", or
   the whole todo (about 50 items)?

## Hooks (2026-12-07, user: "are you aware when you're working vs paused?")
Tool `tools/board` (gh, Project #1 from an untracked config):
  board now "TEXT"            title of the Doing-now card (#1)
  board add STATUS "TITLE" [BODY]   new card in a column
  board move N STATUS         move card N (Done also closes the issue)
  board list [STATUS...]      short list (start hook uses it)
Automatic, so the card is never stale:
- Stop hook, on an allowed WAITING stop: `board now "Idle: <WAITING text>"`
  (in the background: never delays or blocks the stop).
- UserPromptSubmit hook (user message): `board now "Working: on your
  message of HH:MM"`. Claude refines it with `board now` per task.
- Start hook: lists Inbox + Now from the board (timeout 10 s; if gh fails,
  it says so and the session goes on).
Tests: fake gh logs calls; hooks must fail open and stay fast.

## Wake an idle Claude (2026-12-07)
Gap: `board news` runs in the Stop hook, so it only helps while Claude
works. When idle (after a WAITING stop), nothing runs.
- Stop hook, allowed WAITING: writes state/claude-idle (the WAITING line).
- UserPromptSubmit hook: removes it (Claude is working again).
- wake-idle-claude.sh, user timer every 2 min: idle file + tmux session
  `work` + no key press by an attached client in 90 s (user typing) +
  `board news` not empty -> `tmux send-keys -l` one line
  "Board news (automated wake-up from GitHub): ..." + Enter. Logs it.
- Esc (user interrupt) runs no Stop hook -> no idle file -> no wake.
Tests: fake tmux + fake board.
