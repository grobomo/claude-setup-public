# 0117: the live issue desk is its own short-lived session, not a reserved builder (#1320)
<!-- Index: 0117 Live issue desk: own short-lived session (#1320) -->

Topics: workers

Status: accepted (manager decision; no new software, no boundary change)

## Context
The user (#1320) wants a Claude to answer at once while they have an issue page open in the app, "like assigning a worker to follow the CEO around". Four builders (claude2-5) take cards from the router. A builder mid-turn hands over items only when its turn ends (minutes), and priority 1 is to keep every builder busy.

## Options
- (a) Reserve one builder while the user watches: it stops taking cards and polls for items. Idles a builder for every visit; a builder already mid-card answers late.
- (b) The manager answers watched items first. The manager is often mid-turn (reviews, trains); same lag, and it stacks on the manager's queue.
- (c) A separate desk session per watched card (`claude -p`, resumed per message within one visit), started by a small always-on loop. No builder is taken; reply in about the session start time.
- (d) The read-only receptionist (Haiku). Fast, but cannot do the quick fixes the user asked for.

## Choice
(c). Manager-only actions found by the desk go to the manager as urgent items.

## Why
It meets "reply asap" without breaking "keep every worker busy", and costs tokens only while the user is actually chatting. Limits: one desk at a time, 10 turns per message, sonnet.

Plan: [live-issue-desk](../plans/live-issue-desk.md).
