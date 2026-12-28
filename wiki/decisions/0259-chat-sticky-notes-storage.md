# 0259: Chat sticky notes live in a local state file, not a repo label (#3733)
<!-- Index: 0259: Chat sticky notes storage || local chain file, not a label on the comms repo (#3733) -->
Topics: comms-app security

Status: proposed 2026-12-28 (worker, plan [receptionist-front-desk.md](../plans/receptionist-front-desk.md) step 4, part of #1728). Builds on 0240 (linked, not edited).

## Context
The chat shows one box per open receptionist question or task. Where do the notes live? The user's condition: the choice must not interfere with other comms and must not open a security hole.

## Options
1. A label (or issue) on the existing comms repo, one per note.
2. The local hash-chained `receptionist-notes` file of 0240 (0600, written only by the app server).

## Comparison
- Router: with a label/issue, the router could read a note issue as a card and route it. A local file is invisible to it.
- Board counts: note issues would show in board and Queued counts. A local file adds none.
- Queued routing: a note issue could enter Queued routing and start a worker. A local file cannot.
- GitHub write budget: each note, and each "done", costs a write. A local file costs none.
- Write token in the chat path: the label needs a repo write token reachable from chat. The local file needs none; the receptionist keeps Read, Grep, Glob only.
- Secrets in note text: on GitHub the text is stored off the machine and cannot be taken back. Locally the server refuses token-like text (and caps it at 400 chars) before it is written.

## Choice
Option 2, as in 0240. Edit or cut of a line, including the last one (a separate head file keeps count and last hash), makes the read fail loudly with a 500 and a note in the row; a fix is a new record.

## Why
It touches no other comms path: no issue, label, router input or token is added, so nothing else changes and no new write right appears. Limit: a root user can rewrite both the chain and the head file, as with other local logs.
