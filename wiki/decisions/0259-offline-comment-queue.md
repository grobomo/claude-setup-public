# 0259: comments typed while GitHub is down are queued on the server (#1656)
<!-- Index: 0259 Offline comment queue and read cache (#1656) -->

Topics: comms-app

Status: accepted (worker decision, reviewed in the PR; part of #1632)

## Context
The issue page already shows the last good copy marked "stale" when GitHub answers an error (#1632, PR 1436). The other half of the addendum was missing: a comment typed while GitHub is down was refused ("failed, send again"), and the user had to keep the text and retry.

## Options
- (a) Queue in the browser (localStorage plus a retry timer, or a service worker with Background Sync). Background Sync is not available in Safari on iOS, which the user reads the app on, and a queue held in one browser is lost when the page or tab goes.
- (b) Queue on the app server (a small JSON file in the state dir, a timer that posts it). Works for any browser, survives a reload, and the server is the one that talks to GitHub, so it knows when GitHub is back.
- (c) Do nothing; keep "text kept, send again".

## Choice
(b). The server answers 202 "queued" when GitHub cannot be reached (rate limit, timeout, network: `comment_queue.is_transient`); a real error (for example 422) is still refused at once, so a bad comment is never held back. Rules:
- The queue is posted oldest first and stops at the first failure, so the order is kept. A new comment never passes an older queued one.
- The client sends one `key` per tap. A key that is queued or posted is not queued or posted again, so a retry after a lost reply makes no duplicate. The last 200 posted keys are kept.
- A comment leaves the file only after GitHub accepted it. A crash between accept and save can post one twice: accepted, because it is rare and a lost comment is worse.
- The issue page lists queued comments as "queued, sends when GitHub is back"; a timer (30 s) posts them.

Read cache: unchanged from #1632 (stale-while-revalidate plus a last-good copy with a time). No new cache layer; a second copy in the browser would only add a second place to be stale.

## Why
Simplest design that works on the user's phone browser and keeps order and no duplicates. Tests: modules/comms-app/tests/test_comment_queue.py (real HTTP handler, fake gh) and the route checks in test_issue_offline_copy.py. The page JS itself still cannot run here (no node or browser); the browser run is the CI Playwright job.
