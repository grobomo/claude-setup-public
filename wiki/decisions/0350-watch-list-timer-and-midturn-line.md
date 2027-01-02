# 0350: the watch list is shown first, checked by a 5-min timer, and named mid-turn
<!-- Index: Decision 0350: watch list first, timer, mid-turn line || #4988, RCA 0238 -->
Topics: deploy-and-services workers

Status: accepted (#4988, RCA 0238)

## Context
The manager never saw its watch notes (RCA 0238): the 2 KB preview cut them off, checks ran only in the Stop hook, and merged cards never closed their notes.

## Options
1. Only move the list up in SESSION FACTS. Fixes the start, not a long turn, and notes still never close by themselves.
2. Reuse claude-wake.timer for the checks. Couples the checks to the wake run and its env file.
3. A small own timer unit (claude-watch, 5 min) plus a PostToolUse hook, plus the list first.

## Choice
Option 3. The list is the second line of SESSION FACTS (8 lines, due first); the open ask is capped at 300 chars. A hook adds "WATCH: N due: ..." at most once per 10 min. The timer runs `manager-watch check --due`, which first closes duplicates and notes whose key is done.

## Why
Each channel covers a gap of the others: start, mid-turn, and nobody-looking. A timer needs no memory. The unit is a copy of the merge-sweep shape, so the installer and unit-drift test cover it.
