# 0264: Receptionist activity log is a second local hash chain (#3819)
<!-- Index: 0264: Receptionist activity in its own local chain || beside the notes chain (#3819) -->
Topics: comms-app security

Status: accepted 2026-12-28 (worker, follow-up to decision 0240, supersedes nothing; part of #1728).

## Context
Decision 0240 chose local hash chains for receptionist notes and activity. Main has the notes chain (`modules/comms-app/notes_chain.py`, #3733) but no activity chain. The user wants two separate append-only chains written by the app server; the receptionist model keeps Read, Grep, Glob and never writes.

## Options
1. GitHub issue (or comment) per receptionist turn. Visible on the board, but a new GitHub write path with a token near the chat, API cost per turn, and board noise.
2. Local log: a second chain file `receptionist-activity`, same format as the notes chain (prev, h, `.head`, verify on read, 0600, lock).

## Choice
Option 2: `modules/comms-app/activity_chain.py`. One line per turn: at, sid, kind, text (300 chars max). Secret-shaped text is refused, as in the notes chain (it reuses `notes_chain.screen` and `_hash`).

## Why
The user's security concern: no token and no new GitHub write path in the chat path; tampering (edit, cut, reorder) shows on read. A separate file keeps a broken notes chain from hiding activity and the reverse (0240 option 3).

## Later
A later card wires `append` into serve-comms-app.py and adds the off-box copy.
