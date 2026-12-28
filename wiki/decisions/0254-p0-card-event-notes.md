# 0254: P0 card gets three kinds of note (filed, closed, needs you)
<!-- Index: P0 card notes: filed, closed, needs you || #3685 -->
Topics: workers

Status: accepted (#3685, part of #1728)

Supersedes the part of decision 0172 that says the P0 card gets no per-child notes. Split notes (the "split this P0 into" comment) stay out.

## Context
The user reads the P0 card on a phone and wants its progress there, one line per event, not the split noise 0172 removed.

## Choice
The P0 card gets exactly three notes:
1. Filed: a new p0-of-N card (the existing filing note).
2. Closed: "#N TITLE: closed (PR M)", from a clock job.
3. Needs you: "#N TITLE: needs you: STATUS" when a card moves to Waiting on user or Pending approval.

## Why
Closed and needs-you are the two events the user acts on or wants to see. Notes 2 and 3 come from `tools/post-p0-card-events` (job `p0-card-events`), which keeps its state in `p0-card-events.json`: one note per event, none for an unchanged board, one more if a card leaves and re-enters needs-you.
