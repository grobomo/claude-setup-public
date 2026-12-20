# Plan: reaction count shows at once (#184)
<!-- Index: Reactions show at once (#184) || live -->

Status: done 2026-12-11 (#184).

Ask (user, #184): "make emoji count appear immediately after I tap it, and then if it fails to post then undo it."

Today: a tap posts, waits for GitHub (1-2 s), then reloads the thread to show the new count.

## Choice
Optimistic update: change the button first, post in the background, restore it if the post fails. The reload after success stays, so the count matches GitHub (other people's reactions too). The server only adds reactions (GitHub ignores a repeat), so a button already "on" does not change.

## Steps (tests first)
1. Tap a reaction that is not "on": it turns "on" and its count goes up by 1 before the post returns.
2. Post fails (HTTP error or no network): button text and color go back; "failed (...)" shows.
3. Post works: reload the thread, keeping the scroll place (#122).
4. Mutants: no instant count; no undo on failure.

## Built (2026-12-11)
`react()` in serve-comms-app.py. Static check RI1; Playwright (take-screenshots.py) slows the react fetch, reads the button right after the tap, and checks it is restored after the fake 400.

## Undo
Revert the commit; restart the app.
