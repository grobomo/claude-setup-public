# 0348: user key cards skip the P0 hold
<!-- Index: Decision 0348: user key cards skip the P0 hold || P1 plus p0-of-N, #4960 -->
Topics: workers

Status: accepted (#4960, RCA user-key-card-held-behind-p0)

## Context
The router holds a Queued card with no p0-of label while a P0 is open. A card from a user key (top priority) got no such label and waited behind 38 cards.

## Options
A: give user cards p0-of-N only. B: label P0 itself (would outrank real P0 cards). C: P1 plus p0-of-N (chosen).

## Choice and why
C. p0-of-N lets the router start it; P1 sorts it first within the P0's cards; it is not P0, so real P0 cards still come first. N comes from the router's P0 file (one source, like #4892); no P0 file gives P1 only.
