# 0236: Assign one worker to one card on the user's word (#3384, renamed in #3950)
<!-- Index: 0236 Assign one worker to one card || draft, amends 0188 -->
Topics: workers

Status: draft, 2026-12-26. Part of #1728. Amends decision 0188.

## Context
Decision 0188 gives idle workers only P0 cards while the P0 is open. The user sometimes wants one worker kept on one card (first case: #1199), P0 or not, with no other worker on it.

## Options
1. A label on the card only: says which card, not which worker, and any worker could take it.
2. A pin file per worker, written by tools/assign-worker WORKER CARD. Chosen.

## Choice
STATE_DIR/PIN/WORKER holds a card number. The router then:
- gives that worker only card N or a card labelled assign-of-N, even during a P0 (amends 0188 for that worker only);
- never gives N or an assign-of-N card to another worker;
- with nothing to start, sets the worker's heartbeat state "pinned": no split run, no standby fix of another card's PR, no fix of another card's PR first.
tools/assign-worker --clear WORKER removes the pin. Each call writes one claude-work.log line.

## Why
A file per worker is the same shape as STOP-ONE and LOGIN-MISSING: easy to set, see and undo, and no board change.

## Cost
A pinned worker sits idle while N waits on review. Fix runs for its other PRs wait until the pin is cleared.
