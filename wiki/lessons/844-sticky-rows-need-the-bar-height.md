# Lesson: 844: a fixed bar at the top shifts every sticky row

- Pinning a bar at the top pushes the page header and every sticky row down by its height. The sticky rows chain their `top` off `--hh` (header height), so add the bar height to `--hh` in the one place that measures it, instead of editing each `top:calc(...)` (exact-string tests pin them).
- Observe the bar with the ResizeObserver, or `--hh` goes stale when buttons come or go.
- The comms-app JS is split over files (`app.js`, `top.js`): curl the right one in a string check.
- A sheet adds `body.lock` (fixed, overflow hidden), so the body becomes its own scroll box. Chrome then measures a sticky `top` from inside the body's padding: the title dropped one more bar height (CI shot: title text at y=133, not 80) and the sheet, which starts at 4% + bar, hid it (#208). Fix: `body.lock.list.hasap h1{top:0}`; the padding already clears the bar.
- No local Chrome? Download the CI artifact (`gh run download RUN -n comms-app-screenshots`) and look at the PNGs: it showed the cause in one view.

The conversation view has its own fixed title at top 0 (over the bar), so its sheet starts at `--hh - --ah`, not `--hh`. Browser checks written for a title at 0 must expect the bar height (CI #844 fix run 3).

A rebase conflict resolved by "keep mine" can undo a neighbour's change on the same CSS line (here main's #sbar padding .2em became .3em again). After a rebase, word-diff the file against main: only your own changes should show. And a fixed element has `offsetParent` null: do not test it to ask "is it shown" (fix run 4).
