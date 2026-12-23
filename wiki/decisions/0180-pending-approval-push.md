# 0180: A third phone alert: a card enters Pending approval (#2256)
<!-- Index: 0180 Push when a card enters Pending approval (amends 0150) -->
Topics: comms-app

Status: accepted (manager decides, decision 0069; user request on #1728, 2026-12-22)

## Context
Decision 0150 allowed two push events (deadline arrived, ready early). The user asked on #1728 for a third: a card moving into Pending approval.

## Options
- (a) Push on each entry into Pending approval, found by the 3-minute deadline tick comparing the board with the last list it saw.
- (b) Push from the code that moves cards: touches many tools, easy to miss one.

## Choice
(a). `deadline_push.py tick` reads `tools/board cards-json`, keeps the Pending approval card numbers in `approval-cards.json`, and records one `approval` event per new number (a card that leaves and returns pushes again). The first run records the cards already waiting without a push. If the board cannot be read, nothing changes. Badge = unseen deadline events + unseen approval events whose card is still waiting; opening the app clears it. No other event pushes (test). Amends 0150; 0111 stays for the gsu run itself.

## Why
(a) is one place, needs no change to the movers, and fails quiet. Delay is at most 3 minutes. Community check: none, small amendment of an accepted design (global rule 7 covered by 0150).
