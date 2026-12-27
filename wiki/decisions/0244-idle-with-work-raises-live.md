<!-- Index: 0244 idle-with-work raises live || PAIN_DETECT_LIVE_LIST (#3514) -->
# 0244: idle-with-work raises live, the other sensors stay read-only (#3514)

Topics: pain
Status: accepted

## Context
Decision 0226 made all pain detectors read-only first. The idle-with-work sensor is proven, and its pain (idle workers while cards wait) goes unseen while read-only. Part of #1728.

## Options
1. PAIN_DETECT_LIVE=1: every sensor raises, including unproven ones.
2. PAIN_DETECT_LIVE_LIST=NAME,NAME: only the named sensors get PAIN_RAISE=1.

## Choice
Option 2. tools/run-pain-detectors reads the list; the pain-restarts --pass step sets it to idle-with-work. Unset or empty: no sensor raises. PAIN_DETECT_LIVE=1 still raises all.

## Why
Raise one proven sensor without opening the rest. Undo: revert the PR. Builds on decision 0226 (wiki/decisions/0226-pain-detectors-read-only-first.md).
