# Plan: "what is Claude doing" line in the todo app (#132)
<!-- Index: Claude status line in the todo app (#132) || done (claude2 too) -->

Status: done 2026-12-10 (steps 1-3 and task line via tools/doing; claude2 hook done too). Card #132.
Howto: [howto/status-line.md](../howto/status-line.md).

## Why
The user sometimes sees no update for a while and wonders why.
They asked for a one-line status per Claude instance under the
search bar, like a reply to "what are you doing?" on chat.

## Design (no model call first)
- Every Bash call already carries a plain-English `description`
  ("Run the e2e test locally"). That is a ready status line.
- A PreToolUse command hook (no LLM, no tokens) writes
  `~/.local/state/claude-setup/status/NAME.json`:
  time, card (the board's Now card being worked), and the text
  (Bash description, or "Editing FILE" / "Reading FILE").
  Only the file's base name, never full paths or command text.
- comms-app `/api/status` reads those files. The app shows one
  line per instance under the search bar:
  `claude: Run the e2e test (#68), 2 min ago`.
  Older than 15 min: "idle since HH:MM". It refreshes with the
  existing live update (#126).
- Haiku every 5 min (the user's idea) is the fallback, only if
  the raw lines read badly in practice. Reason: zero tokens vs
  about 288 Haiku calls a day per instance (#129: trim waste).

## Privacy
Descriptions can name files or hosts. The hook keeps only the
description text, cut to 80 chars; the app is private (behind
the VPN). Nothing goes to GitHub or the public repo.

## Other instances
claude2 (#107) is a separate account.
Done 2026-12-10 without a shared dir:
- claude2 runs the same hook (copy in
  ~claude2/.local/bin, own settings).
- It writes its own status dir (0700).
- POSIX ACL: claude gets r-x on that
  dir (default r-- on files), x on the
  parent dirs. Needs the acl package
  (gsu plan 75).
- comms-app.env (untracked):
  CLAUDE_STATUS_DIRS=<claude2 dir>.
Gotcha: x on claude2's home lets claude
read its world-readable files. No new
access: tools/as-claude2 already can.

## Steps
1. Hook script + test (mutation on a copy).
2. `/api/status` + line in the app + fake-gh test + screenshot.
3. Ship, view the screenshot, reply on #132.
