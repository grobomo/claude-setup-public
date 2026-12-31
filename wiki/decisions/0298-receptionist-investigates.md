# 0298: The receptionist investigates before it answers (#4324)
<!-- Index: 0298 Receptionist investigates before it answers || accepted, part of #1728 -->
Topics: comms-app

## Context
User (2026-12-30): "the point of the receptionist is that you'll investigate updates for me, not guess based on incomplete information ... You should be reading case comments and alarm statuses and researching wiki ... If info is incomplete you need to investigate further, and say when you can't".
The receptionist read only snapshot files and answered a status question from a stale one.

## Options
1. Give the receptionist a GitHub token and a shell: it can look itself. Rejected: a model that reads untrusted comments would hold a token.
2. Make the snapshots bigger and more often: still stale between writes, no "fetched at" proof, wastes calls.
3. An outside fetcher writes fresh read-only files per issue named in the chat, plus alarms and session facts; the model keeps Read, Grep, Glob and must state what it could not see.

## Choice
Option 3. Plan: wiki/plans/receptionist-investigates.md (phases, cost cap, tests).

## Why
Least privilege: the model gets no token and no shell, so injected text in a comment cannot act. The fetch time on line 1 makes freshness checkable, and "say when you can't" becomes a rule with a test. Same split as the web lookup (the pattern of wiki/decisions/0033-agent-firewall.md).
