# Decision 0357: one Open asks page for every question that needs the user (#5117)
<!-- Index: Decision: one Open asks page in the comms app || #5117, dl-1ab3e654 -->
Topics: comms-app

## Context
The user, 2027-01-01 20:23:25 CST: "I don't like how ask buttons are presented anyway. I'd rather build an "open asks" page where each ask is summarized and I'm presented with options and ability to chat with manager about it live. Rather than cluttering each issue details page let's just centralize where all questions needing me are asked, then that system adds my answers as a comment to the relevant case. Any questions that can be answered by an agent should be before they get to me." Earlier (20:17, 20:18) they asked why ok|problem shows while sub tasks are open, and that open asks should not block new notes.

## Options
- A: keep buttons on each card page (status quo): rejected, the user said it clutters the page.
- B: a new page plus `api/open-asks`; a tap posts through the existing `api/reply`: chosen.
- C: a summary by a model call per ask: rejected for now, a model call per ask on each page open costs tokens and time; the first sentences of the question are plain enough.

## Choice
B, in three cards (decided by the manager): A (this one) builds the page, `/open-asks` and `/api/open-asks`, reusing `open_asks` and `pending_ask`, so the page and the list's red dot agree. An answer tap calls `api/reply`, so the comment and `mark_answered` are unchanged. "Chat with manager" opens the existing chat with the card and the question prefilled (the live manager is card #4978). B: agents answer first; only approvals, goal realignment and logins reach the page (decision 0069). C: remove the per-card buttons and the note blocking. The per-card buttons stay until the page is live and used.

## Why
One place to look on a phone, one habit. Reusing `api/reply` means no second way to answer and no new security scope.
