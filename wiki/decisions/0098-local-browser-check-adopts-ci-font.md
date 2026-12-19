# 0098: the local browser check adopts CI's font (#1033)
<!-- Index: 0098: Local browser check adopts CI font (#1033) || accepted -->

Status: accepted

## Context
Layout checks fail in CI but pass locally, because fonts differ
(#867). PR 787 forced one shipped font (DejaVu Sans) on every page,
in CI too. CI layout moved (#215, #217, #956 at 341 px, click
timeouts); 3 extra fix runs later it was still red (stuck, #1065).

## Options
- A. Keep forcing one font and re-tune every layout check.
- B. Split: font for local only now, CI switch later.
- C. CI stays native; the local check adopts CI's font.

## Choice
C. PR 787 closed as superseded; #1033 respecified.

## Why
Every CI layout check is calibrated to CI's native font; CI is the
reference and gates merges. Changing only the local side has no
effect on CI, so no check needs re-tuning.
