# Plan: Now group above pinned (#186)
<!-- Index: Now group above pinned (#186) || live -->

Status: done 2026-12-11 (#186; `nowl` list in the comms app).

Ask (user, #186): "move now group to the top of item list, above pinned items ... easily verify which item is being worked on".

## Choice
A new list `#nowl` above the pinned block. Now cards render there, with their copy in the main list hidden until a search (the trick pinned cards use, #145), so search still finds them. The Now block is not sticky: only the title and the pinned block float, as today (#175). The same group rule as today: a Now card with an unread dot stays under "Needs you".

## Tests
- NW1: page has `<ul id="nowl" hidden></ul><ul id="pins"`.
- NW2: show() puts Now rows in `#nowl` and marks the list copy hidden (`row(i,L,pin||nw)`); filter() hides `#nowl` while searching.
- CI Playwright: the Now card is above the first pinned card, and its list copy is hidden (screenshot 4e-now-above-pins).
- Mutants: nowl missing from the page (NW1 fails); Now rows left in the main list (NW2 fails); nowl shown during search (NW2 fails). All 3 caught.

## Undo
Revert the commit; restart comms-app.
