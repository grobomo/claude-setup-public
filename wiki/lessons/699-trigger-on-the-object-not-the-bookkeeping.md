# Lesson: drive a sweep from the objects that need work, not from your own bookkeeping rows (#699)

The merge sweep waits for a saved auto-review of each open worker PR. But the router started reviews only from its routes table: `review()` ran for cards whose row was in state "review". PRs with no row (card closed or relabeled, PR opened outside a route: #636, #693) never got a review, and the sweep logged "no saved review of the head commit and PR body yet" every tick, forever. Fix: each tick, `orphans()` lists every open PR on a worker branch (`route-prs --open`) and reviews the ones no route covers.

A second stall had the same shape. "changes" in route-prs means "a manager ask newer than the head commit". A worker who answers with a PR-body edit (a waiver line, #635) makes no commit, so "changes" stays true forever and the PR burned fix runs until the cap (#658). #635 already keyed reviews on head + body tag; the fix (`body_answers()`) uses that key: the last "changes" verdict was on this commit but an older body, and no newer manager ask -> review, not fix.

Check: for each "waiting for X" state, ask "which event clears it, and does every way out of the state produce that event?". A body edit is not a commit; a closed card is not a route. Source: tools/route-cards-to-workers (`review()`, #635 head-BODYTAG key), tools/route-prs (`ask()`).
