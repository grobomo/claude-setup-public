# 0172: P0 split notes go to the journal, not the P0 card
<!-- Index: P0 split notes go to the journal, not the P0 card || #2066 -->
Topics: workers

Status: accepted (#2066, part of #1728)

## Context
When a worker split a P0 card, the router posted "WORKER split this P0 into: #A #B" as a comment on the P0 card. The user (board card 1728, 2026-12-22): "There's a lot of noise with all the split comments. Are these necessary for tracking?" 10 of the last 15 comments on card 1728 were these notes. Nothing reads the comment (grep of tools/ and modules/ finds only the writer).

## Options
1. Keep the comment (noise).
2. Drop the comment; keep the `splits` table row (`made`) and the journal line `split: #N by WORKER: ...`. Each new card has the p0-of-N label and a "(part of #N)" title, so the board shows the link.

## Choice
Option 2. The router no longer posts the note.

## Why
The same facts are already kept in the db, the journal and the new cards. The comment added no information and buried real comments.
