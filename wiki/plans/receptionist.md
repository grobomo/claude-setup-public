# Plan: sketch pad + receptionist chat in the web app (#80)

Status: accepted 2026-12-08 (user, #80; routing decided below). Build
after the weekly usage reset, one step at a time.

## Ask (user, #80)
"draw like Microsoft paint in a special page of the web app, and
whatever picture I draw will be sent to secretary" ... "a chat box ...
for when I have a quick question" ... "call it receptionist ... route
me to the secretary when I start discussing an issue. Otherwise chats
just stay in chat logs ... haiku level simple chat with the ability to
read the wiki and answer questions about the project".

## Steps
1. Sketch page (/sketch): canvas, finger drawing, pen sizes, a few
   colors, eraser, undo, clear. "Send" posts the PNG to the app; the app
   stores it in the private repo (images/sketch-<time>.png) and queues
   a secretary item with the link. Checked 2026-12-08: the issue
   comment API takes only a text `body`; the contents API takes base64
   files (docs.github.com/en/rest/issues/comments, .../repos/contents).
   DONE 2026-12-08 19:30 CST: tests K1-K7 + secretary 29-31; live
   end-to-end over WireGuard (test file removed after).
2. Receptionist (/chat): one chat box. Backend: Claude Code with the
   Haiku model, non-interactive, read-only tools (read/search the wiki
   and the open-issue list), no write tools, no shell. Every chat saved
   to a log (state dir, private). Exact CLI flags from the Claude Code
   docs before building (not from memory).
3. Routing (user, #80, 2026-12-08: no question to the user, silent):
   the receptionist NEVER writes to GitHub. When a chat is about an
   issue she tags it (#N + one-line why) and drops the transcript into
   the secretary queue. Claude checks the tag, then posts the
   transcript on that issue (or the right one). Why this middle way:
   a wrong Haiku guess or a prompt-injected chat never reaches GitHub
   unreviewed.

## Limits and costs
- Haiku counts toward the user's Claude usage limit: log tokens per
  chat; show them on the usage page (#72).
- Reachable only over WireGuard (same app, same token + origin checks).

## Tests (before building)
Canvas sends a PNG and nothing else (type + size limit); chat backend
cannot write files or run commands (prove with a prompt that asks it
to); a routed chat lands in the queue, not on GitHub.
