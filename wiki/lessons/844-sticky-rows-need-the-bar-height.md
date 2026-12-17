# Lesson: 844: a bar that adds height or shifts the title breaks neighbours

- A fixed bar at the very top needed page padding and moved the title, so the first card slid past 300 px (#956 check) and the ? button, which follows the title row's centre, moved down under the chat panel (CI: `<iframe id="chatframe">` intercepted the click). One cause, two failing checks.
- Tried and failed: (1) bar at the top with page padding: first card 344 px, ? covered. (2) stacked bar between usage row and search row: the usage row stays pinned but the search row moves down by the bar height, so #446 (search right under usage), #175 and #956 (357 px) fail.
- Overlay (bar over the usage row, nothing moves) passed layout checks but covered `#usage`: the click timed out (#956 scene). A bar may not cover anything tappable.
- Working design: bar under title and links; `--ah` (bar height) is added to the sticky tops of `#usage`, `#sbar`, `#ubar` and the scroll margins, and `#usage` gets `margin-top:var(--ah)`. Relative gaps (#446, #175) hold because every row moves by the same amount; no body padding, `--hh`/`--lh`/`--uh` untouched. #956 measures first card minus `--ah`.
- For any fixed overlay, check by `elementFromPoint` AND a real click on every control near it.
- Reading the failure array helps: in #446 `sbar.top - usage.bottom` was 54 = the bar height, which named the cause at once.
- Read the CI error before guessing: "which element intercepts" plus a look at what moves the clicked element (`al()` in help.js) beat two rounds of blind patches.
- A fixed element has `offsetParent` null: do not use it to ask "is it shown".
- After a rebase, word-diff against main: a "keep mine" resolution can undo a neighbour's change on the same long CSS line.
- No local Chrome (#694): CI is the only browser; download its artifact (`gh run download RUN -n comms-app-screenshots`) to see the PNGs.

Check relative, not absolute (#844): a fixed 300 px limit on "first card minus bar" failed with 1 and 3 deploys alike (389), so the bar height was right and the page had an unrelated constant. Compare with the same page with no deploy instead: the difference is the thing the CSS controls. If you cannot run the browser here, say so and print the numbers in the FAIL line.
