# 0240: Receptionist notes and activity are local hash chains (#3456)
<!-- Index: 0240: Receptionist notes in local chain files || not one issue per note (#3456) -->
Topics: comms-app security

Status: accepted 2026-12-27 (worker, plan [receptionist-front-desk.md](../plans/receptionist-front-desk.md), part of #1728).

## Context
The front desk needs sticky notes and a record of what the receptionist did. The receptionist is the chat-facing Claude and must stay on Read, Grep and Glob: it can never write a file or call a service.

## Options
1. One GitHub issue per note. Visible on the board, but one note costs an API call and an issue, floods the board the user reads on a phone, needs a token with write rights inside the chat path, and hits rate limits.
2. Local append-only hash-chained logs, one line per event, each line holding the hash of the one before. No network, no token, and tampering shows when the chain is verified.
3. A single shared chain file for both. Simpler, but notes (user text) and activity (desk log) would mix, so one reader's cut would break the other.

## Choice
Option 2 with two separate chain files: `receptionist-activity` and `receptionist-notes`, in the app state dir (0600), written only by the app server. The receptionist reads them with Read, Grep and Glob and has no write tool, so it cannot forge or erase a line.

## Why
Writes stay in the one process that already has the state dir; the receptionist's tool list does not grow. Two files keep a damaged notes chain from hiding the activity record. A chain detects edits; it does not stop a root user, which is the same limit as the other local logs.

## Limits
Notes do not appear on the board. A corrupt chain stops reads of that file only and says so in the app; a fix is a new record, not an edit.
