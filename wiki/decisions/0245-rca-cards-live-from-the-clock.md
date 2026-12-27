# 0245: RCA cards are requested live from a clock user job
<!-- Index: 0245 Pain RCA cards: a clock job checks each fingerprint every tick (#3516) -->
Topics: pain clock

Status: accepted, 2026-12-27 (card #3516, planner draft RCA-wire, part of #1728).

## Context
modules/pain/rca_card.py (#1794) turns 3 cases of one fingerprint in 7 days into one RCA card request, but nothing called it ("Phase 5 wires it").

## Options
1. Call it from the responder when a case opens: couples the responder to the board and to GET /cases scans.
2. A clock user job every tick (15 min): independent, one failure never stops the responder, and rca_card already dedupes per fingerprint per 7 days.

## Choice
Option 2: modules/clock/user-jobs.d/pain-rca-check lists the fingerprints of cases opened in the last 7 days and calls rca_card.check for each. Dry run stays the default (hub message only); PAIN_RCA_CARD=1 in the job's environment makes it live (a card through `board add`). Hub down or no token: one stderr line, exit 0.

## Why
Smallest wiring with no new state. Undo: revert the PR.
