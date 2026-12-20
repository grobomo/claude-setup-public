# 0024: status blocks vanish or float away from Now cards
<!-- Index: RCA 0024: status blocks vanish or float away from Now cards -->

Found: 2026-12-15 ~11:51 CST, by the user (screenshots), issue #621.
Fix: this PR (app side). The manager side is a separate card.

## Symptom
- After a refresh the Now cards had no status blocks at all.
- The Manager block floated above the Now group naming a card in
  Verify, so Manager worked "without a card in Now".

## Timeline
Seen by the user more than once (third report). Fixed 2026-12-15.

## Cause chain
1. Why no blocks? `cstat()` returned early when the status was
   unchanged and "any `.cb` exists". The alarm block is a `.cb`, so
   the guard held even with no worker block on the page.
2. Why was nothing redrawn after the list? `show()` only hands
   blocks back and calls `attach()`; it never checked that every
   block was still there.
3. Why no hint on failure? `fetch("api/status")` had no retry and
   no message on a slow or failed reply (CPU was at 99-100%).
4. Why a floating Manager block? A block with no Now card for its
   `#N` stayed in `#cstat`, drawn like an idle one: not marked.

## Why tests missed it
The page tests are string checks on app.js; none asserted what the
guard compares. CI has no JS runtime here, so no behaviour test.

## Why nobody noticed sooner
A block missing looks like "nobody is working". No alarm.

## Fix
- Guard: skip only if every block of the last status is in the page
  (`cmiss()`); `show()` redraws when one is missing.
- Failed or non-200 fetch: keep the drawn blocks, add "status:
  retrying", retry in 5 s (one timer).
- A busy block without a Now card (list loaded) goes to the top,
  red, "no Now card"; it joins its card when one appears.
- Tests AT1, AT3-AT6, SR4 in modules/comms-app/tests.

## Prevention
- Mutation: the old guard fails AT3.
- Open: a browser test of the real redraw (take-screenshots.py has
  Playwright); not run here, no browser on the worker host.
