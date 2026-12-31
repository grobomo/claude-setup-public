# 0326: a delegate key naming a P0 card goes to the supply band
<!-- Index: 0326 P0 key band from facts || extends 0321, #4633 -->
Topics: workers

Status: accepted. Extends 0321.

## Context
RCA 0154: an untagged P0 key waited 5 h in the rest band.

## Options
- A (chosen): the collector's supply test also matches the text facts `p0-of-N`, `P0 of #N`, `P0 card #N`. Old rows are covered too; no new field.
- B: tools/delegate refuses a P0 text with no tag (exit 2). Needs the manager to retype; the tag stays a hand step.

## Choice
A. The band is decided in the collector, so the rule lives there (one place).

## Undo
Revert the PR.
