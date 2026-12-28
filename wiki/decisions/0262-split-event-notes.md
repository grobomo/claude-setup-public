# 0262: Split notes on a P0 card: only creation, close and needs-you
<!-- Index: Split notes on a P0 card: only creation, close and needs-you || #3801, supersedes 0172 -->
Topics: workers

Status: accepted (#3801, part of #1728). Supersedes 0172 (which is not edited).

## Context
0172 moved split notes to the journal because of noise. The user (chat 2026-12-27) asked for a comment on the P0 card only when a sub-card is created, closes, or needs them. Creation rows already exist (split_map_note, #3598, #3711).

## Options
1. Journal only (0172): the user sees nothing of close or needs-you.
2. A note per event, posted once each (chosen).

## Choice
Router tick step `split_event_notes` (tools/route-cards-to-workers): a p0-of-N card in Done or CLOSED gets "#N TITLE: closed, PR URL"; in Waiting on user or Pending approval, "#N TITLE: needs you: STATUS"; a worker flag adds "#N TITLE: needs you: TEXT". No other split comments. STATE/split-event-notes.json keys (card:event) so each posts once.

## Why
Few, meaningful notes; the state file survives restarts. A card that goes Waiting again after leaving it posts no second note (one per card and event kind): accepted, to keep noise down.
