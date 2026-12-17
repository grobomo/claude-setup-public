# Lesson: 844: a bar that adds height or shifts the title breaks neighbours

- A fixed bar at the very top needed page padding and moved the title, so the first card slid past 300 px (#956 check) and the ? button, which follows the title row's centre, moved down under the chat panel (CI: `<iframe id="chatframe">` intercepted the click). One cause, two failing checks.
- Cheaper design: overlay a row that already exists (here the usage row, under title and links) and tell the sticky rows below about it. The sticky rows chain off `--uh`; make `--uh` the larger of the usage row and the bar in the one place that measures it (top.js `hh()`), no `top:calc(...)` edits (exact-string tests pin them).
- Observe the bar with the ResizeObserver, or the variable goes stale when buttons come or go.
- Read the CI error before guessing: "which element intercepts" plus a look at what moves the clicked element (`al()` in help.js) beat two rounds of blind patches.
- A fixed element has `offsetParent` null: do not use it to ask "is it shown".
- After a rebase, word-diff against main: a "keep mine" resolution can undo a neighbour's change on the same long CSS line.
- No local Chrome (#694): CI is the only browser; download its artifact (`gh run download RUN -n comms-app-screenshots`) to see the PNGs.
