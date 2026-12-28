# 0253: idle_with_work RCA requests are live by default
<!-- Index: 0253 Pain RCA: idle_with_work requests file a board card by default, other kinds stay dry run (#3675) -->
Topics: pain clock

Status: accepted, 2026-12-27 (card #3675, planner draft RCA-idle, part of #1728). Builds on decision 0245.

## Context
Decision 0245 wired rca_card.check to a clock job, dry run only: a hub message, no card. A case that stays open past twice its deadline_min (idle workers with work waiting) is the clearest signal that needs a human-visible root-cause card, yet nobody sees a hub message.

## Options
1. Keep all kinds dry run until PAIN_RCA_CARD=1 for everything: no card ever appears without a manual switch.
2. Make every kind live: untested kinds could flood the board.
3. A list of live kinds, PAIN_RCA_LIVE_KINDS, default idle_with_work; every other kind stays dry run. PAIN_RCA_CARD=1 still makes all kinds live.

## Choice
Option 3. rca_card.is_live(kind, enabled) decides per request from the kind of the first case. An explicit enabled argument wins; then PAIN_RCA_CARD=1; then the list. Set empty, the list switches live cards off for every kind.

## Why
One kind with a clear threshold is a small, bounded start. The once-per-7-days-per-fingerprint rule caps cards. More kinds go live by adding a name to the setting, not by editing code. Undo: revert the PR, or set PAIN_RCA_LIVE_KINDS to empty.
