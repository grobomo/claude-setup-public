# 0226: pain detectors run read-only first (#3097)
<!-- Index: 0226 Pain detectors read-only first || tools/run-pain-detectors -->

Topics: pain
Status: accepted

## Context
The clock job of #3089 calls tools/run-pain-detectors. The sensors raise a pain only when PAIN_RAISE=1 (lesson 2281). Part of #1728.

## Options
1. Raise live now: the first run could file cases from unproven sensors.
2. Read-only first: the runner prints "would raise NAME (exit N)" and never sets PAIN_RAISE; PAIN_DETECT_LIVE=1 turns raising on.
3. A cutover pair: a second runner for live, switched in one change.

## Choice
Option 2. One tool, one switch.

## Why
The output shows what would be raised before anything is, and going live is a one-variable change that is easy to undo. A pair would add a second file that can drift. Bad input and timeouts exit 1 so a broken sensor is seen, while a sensor that reports pain exits 0 (that is its job). Undo: revert the PR.
