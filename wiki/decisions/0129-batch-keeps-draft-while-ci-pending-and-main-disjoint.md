# 0129: the batch draft survives a disjoint main move while its CI runs
<!-- Index: 0129 The batch draft survives a disjoint main move while its CI runs -->

Status: accepted, 2026-12-19 (card #1529, manager decision for #1420). Same idea as 0127 (#1523): a main move that touches none of our files is not a reason to start over.

## Context
tools/merge_batch_sweep.py closed the batch draft whenever main moved since the build. Main moves every few minutes (hand-merges, refresh slot) and batch CI takes longer, so a batch was closed and rebuilt before its CI ended and never landed (batch PR 1241 closed 13 minutes after the build with no failed check).

## Options
1. Status quo: rebuild on every main move.
2. While CI is pending and main's new commits share no file with the batch, keep the draft and wait. At green, rebuild onto the new main with the same members (no re-bisect).
3. Merge the old green build when disjoint: weakens the tree gate of hand-merge-pr --batch (merged == tested).

## Choice
Option 2. The tree gate stays strict on purpose (option 3 rejected: throughput must not weaken "merged == tested").
- Main moved, CI pending, compare old..new shares no file with the draft's files: log "main moved but disjoint ... wait", keep the draft.
- Shared file, unreadable compare (ctx.overlap returns None), unreadable CI, or CI already finished: close and rebuild as before.
- ctx.overlap(old, new, files) -> True/False/None; the router implements it with the GitHub compare API (None at 300 or more files).

## Consequences
- A rebuild no longer throws away a CI run that main's move could not affect, until it finishes.
- At green a moved main still means one rebuild and one more CI run; if main keeps moving the batch can still lag. If that shows up, a new record may relax the tree gate; this one does not.
- Tests: tests/test_merge_batch_sweep.py.
