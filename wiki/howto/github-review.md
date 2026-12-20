# How to: the 6-hourly GitHub review
<!-- Index: The 6-hourly GitHub review -->

Queued by `github-review.timer` (00, 06, 12, 18 local time) as one
secretary item. Plan: [plans/secretary-multi-repo-and-review.md](../plans/secretary-multi-repo-and-review.md).

1. `tools/github-review-report` lists, per watched repo:
   UNANSWERED (user spoke last), NO-REPLY (user issue, no comment),
   STALE (3+ days quiet; not for cards in Parked), AFTER-CLOSE (user comment on a closed issue).
2. Reply to every UNANSWERED / NO-REPLY. A question needs an answer or
   a date; never leave the user's words last.
3. STALE: close with a reason if done or obsolete (check the machine,
   not memory: is it installed, merged, live?). Otherwise a one-line
   status.
4. Cards Claude created itself get the `by-claude` label (no NO-REPLY
   noise), but user comments on them are still reported.
5. Board matches reality: `tools/board lint` flags closed issues outside
   Done and open ones in Done (move or reopen), Verify cards with no
   QA watch (#593), stale cards, duplicates.
6. Rerun the report: 0 findings (or each remaining one explained).
7. Every review: `tools/report-ask-answers --days 7 --summary`;
   post the 5 lines on #123. Mondays, first review of the day,
   also `--propose` (#415: queues a card when an answer class
   repeats 3+ times). Plan:
   [ask-answer-analytics](../plans/ask-answer-analytics.md).
8. Notes (#1232): write a file, one line per step (what was found, what was done, card links as #N), then `tools/secretary review-notes ID -F FILE`. It posts the file on the review card through the normal reply checks (phone width rules apply), then closes the item. Plain `done ID` is refused for a review item, so the user never finds an empty card (#1228).
   Closing the item closes the card: the open card titled exactly
   "Deep GitHub review" (step 0 of the item opens it with
   `tools/doing`) is closed with "Review run done (item ID)" and
   moves to Done by itself (#759, #592). No card: nothing happens;
   a gh error only warns.
