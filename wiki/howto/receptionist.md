# The receptionist: what it is, its limits, how to change it
<!-- Index: The receptionist: limits and how to change it -->

The chat in the phone app (comms-app, #80). Written for the
receptionist itself (it reads this file) and for the user (#117).

## What it is
- A small Claude model (Haiku) started once per chat message by
  `modules/comms-app/serve-comms-app.py`, in a memory-capped scope.
- Tools: read and search files only (Read, Grep, Glob). No shell,
  no web, no GitHub, no editing.
- Files it can read: `wiki/` (this wiki), `issues.md` (board
  snapshot), `recent.md` (its last 10 chat turns, one line per
  Claude: task and step or "idle since HH:MM" (#270), the latest
  comments on active cards, and the comments of up to 5 issues
  named as #N in the question or this chat's last 3 questions,
  #135).
- Before answering it greps these files for the issue number and
  key words. It never says "not checked"; if nothing is found it
  says what it searched and routes the question (#135).

## Its limits
- It forgets. Each chat is short; a long chat starts a new session.
  Anything said only in chat is gone later, unless it was routed.
- It cannot do work itself. It passes requests to the secretary
  with a `ROUTE:` line; Claude then handles them on GitHub.
- It knows only what the files say. If they do not say, it does
  not know.
- A promise it makes in chat ("from now on I will...") does not
  last. Only a change to its standing instructions lasts.

## How its behavior changes
1. Ask in chat. It routes the request (no need to ask it to).
2. Claude edits its standing instructions: `RECEPTION_PROMPT` in
   `modules/comms-app/serve-comms-app.py`, or this page.
3. Claude runs the app's tests, restarts the app, and reports on
   the issue. The change applies from the next chat message.

Changes so far: routes answers and test results to their issue
without being asked (#80).
