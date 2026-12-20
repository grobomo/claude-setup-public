# Plan: back goes to the previous issue (#168)
<!-- Index: Back goes to the previous issue (#168) || live -->

Status: done 2026-12-11 (see Built section; phone Back extended in #726).

Ask (user, #168): "Both the side and bottom back buttons when tapped should take you to previous page you were on. But if either button held for more than one second then take me back to home page."

Today: an issue link inside an issue calls `open_(n)` in place; close (side `<`/`x`, bottom Back, pull-down) always returns to the list.

## Choice
An in-app stack `BACK=[]` of issue numbers, only for the on-screen buttons. Not the History API (pushState/popstate): that would also catch the phone's own back gesture, but needs the stack kept in sync with browser history, a known source of bugs (MDN, a11y-dialog #363, jquery-modal #229). Possible follow-up if wanted.

## Steps (tests first)
1. A link to issue M while issue N is open: push N, open M.
2. Tap side or bottom back: stack not empty -> pop and open that issue; empty -> close to the list (as now).
3. Hold either button 1 s: clear the stack, close to the list; the click that follows the hold is ignored. Feedback within 100 ms (ux-principles): the button dims while held.
4. Pull-down on the sheet = tap back (one step).
5. Opening an issue from the list clears the stack.
6. Mutants: no push; no pop (always close); hold ignored; list open keeps the stack.

## Undo
Revert the commit; no server change beyond the app restart.

## Built (2026-12-11)
As planned, plus one fix found on the way: a link tap now shows `#M` and "loading..." at once (as a list tap does). Before, the header kept the old issue's title until the fetch landed, so back would have pushed a wrong title and the page looked unchanged. Tests: BK1-BK3 string checks (4 mutants killed); Playwright in CI: link -> back -> previous issue, back again -> list, hold 1.2 s -> list.
