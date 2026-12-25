# 0217: The merge sweep waits until a PR's Reddit answers are used (#3032)
<!-- Index: 0217 Merge sweep waits for Reddit answers || a summaries comment also starts a fix run -->
Topics: board-and-github workers

Status: accepted (manager decides, decision 0069; card #3032, part of #1728).

## Context
Decision 0071 line 23 says: "Answers come on a later tick, not inline: a worker writes "Reddit: asked via broker" and the fix run uses the comment." Nothing enforced the second half. PR 2672 (#3024) asked two Reddit questions; the merge sweep merged it on green before the broker answered, so its pages still say Pending and no fix run ever read the answer.

## Options
- (a) Hold the merge: a PR whose body has "Reddit-query:" lines does not merge until every query has a router "Reddit summaries" comment and a fix push or a "Reddit: no change" comment came after the newest one. The summaries comment is also a fix-run ask.
- (b) Let it merge and file a follow-up card with the answers. Keeps merges fast, but the merged pages say Pending until someone picks the card, and every query costs a card.
- (c) Drop the broker: no Reddit for workers. Simplest, but loses rule 7 for worker choices (decision 0071's reason).

## Choice
(a). One rule file, tools/reddit_hold.py, is read by route-prs (the "reddit" field and the ask), the broker (query parse) and the merge sweep (the hold), so the three cannot drift (lesson 1259).
- Sweep (tools/route-merge-green-prs): checked in the PR loop before both merge paths (worker and manager-OK) and in the batch-train candidates. Reads the PR comments and commits over REST (lesson 699). The reference time is the newest non-merge commit, so the sweep's own branch update does not release a hold (#1541). Unreadable: held. One log line per tick names the wait. Held over 6 h (REDDIT_HOLD_ALARM): one secretary alert.
- Router: route-prs counts a summaries comment newer than the head commit as an ask (prefixed with a brief: use the summaries and push, or comment "Reddit: no change" with the reason). The router's send-back path then starts the fix run, with the send-back budget (MAX_FIXES, FIX_GAP).
- Author: only comments by the owner login (the account the router posts as) count, both the summaries and "Reddit: no change", in the sweep and in route-prs. A stranger's comment changes nothing (security: anyone can comment on a public PR).
- tools/hand-merge-pr: refuses while held, with the same check (Sweep.reddit_held, no alert), so every merge path checks the hold (lesson 2541).

## Why
It is the only option where the answer reaches the pages before they ship, and it reuses the send-back machinery instead of a new run type. The cost is a delay of one broker tick plus one fix run per PR that asks Reddit, which is rare.

## Consequences
- A query whose text the broker's clean() changes (a link, "@", a backtick) never matches its "Query:" line: the PR waits for the 6 h alert. Rare; the worker can reword the line.
- A fix run that neither pushes nor comments gets the send-back retries (after FIX_GAP, up to MAX_FIXES), then the usual cap alert.
- Undo: revert the PR.
