# 0350: the watch list is shown first, checked on the merge-sweep timer, and named mid-turn
<!-- Index: Decision 0350: watch list first, timer, mid-turn line || #4988, RCA 0238 -->
Topics: deploy-and-services workers

Status: accepted (#4988, RCA 0238)

## Context
The manager never saw its watch notes (RCA 0238): the 2 KB preview cut them off, checks ran only in the Stop hook, and merged cards never closed their notes.

## Options
1. Only move the list up in SESSION FACTS. Fixes the start, not a long turn, and notes still never close by themselves.
2. Reuse claude-wake.timer for the checks. Couples the checks to the wake run and its env file.
3. A small own timer unit (claude-watch, 5 min) plus a PostToolUse hook, plus the list first. Tried first; CI refused it: the keep cap of 12 timers (tests/test_timer_count.sh) is full.
4. Run the checks as an ExecStartPost of claude-merge-sweep.service (every 2 min), plus a PostToolUse hook, plus the list first.

## Choice
Option 4. The list is the second line of SESSION FACTS (8 lines, due first); the open ask is capped at 300 chars. A hook adds "WATCH: N due: ..." at most once per 10 min. The merge-sweep unit runs `manager-watch check --due` after each sweep, which first closes duplicates and notes whose key is done.

## Why
Each channel covers a gap of the others: start, mid-turn, and nobody-looking. A timer needs no memory. No new timer: the existing one is installed and covered by the unit-drift test already, and a failing check never fails the sweep (the `-` prefix).
