# 0184: During the P0 the planner posts live; the outbox path comes at cut-over (#2266)
<!-- Index: 0184 Planner posts its draft cards live through tools/secretary during the P0 -->
Topics: workers

Status: accepted (manager decides, decision 0069; card #2266, part of #1728)

## Context
Workers starve when no p0-of-1728 card is startable. The planner run (modules/runner/start-planner-run) drafts up to 3 cards and posts them on #1728. The rebuilt runner has an outbox (modules/runner/outbox.py) that would hold such posts for review, but it is not live yet (the dispatcher units are drafts, modules/runner/runner.service.draft).

## Options
- (a) Post live now through `tools/secretary say --as "L4 planner"` (the path every live speaker uses).
- (b) Write to the outbox and wait for the cut-over.

## Choice
(a) during the P0. At cut-over the post command (PLANNER_POST_CMD) is switched to the outbox; nothing else changes.

## Why
- The point is to stop the starving now; (b) would post nothing until the cut-over.
- Limits keep it safe: one post per 30 min, at most 3 items, a startable card means no post, steps with code on main or an open card are dropped (tests/runner/test_planner_run.py).
- The post is a comment, not a card: the manager still files the cards.

Community check: none, an internal sequencing choice (rule 7: no outside option to compare).
