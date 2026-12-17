# Lesson: 844: a bar that adds height or shifts the title breaks neighbours

- A fixed bar at the very top needed page padding and moved the title, so the first card slid past 300 px (#956 check) and the ? button, which follows the title row's centre, moved down under the chat panel (CI: `<iframe id="chatframe">` intercepted the click). One cause, two failing checks.
- First tried: overlay the usage row and raise `--uh` to the bar height. Wrong: the usage row is the pinned row the #446/#175 checks measure, and the bar then covers what #956 clicks. Do not cover a row other checks pin.
- Working design: stack it. Title, links, usage row, bar (top = `--hh + --lh + --uh`), search row. Keep `--uh` the usage row height; add `--ah` in extra `body.list.hasap ...` rules, so the exact-string tests for the base rules stay unchanged.
- `apbar()` sets `--ah` whenever the buttons change, so no extra observer is needed.
- Read the CI error before guessing: "which element intercepts" plus a look at what moves the clicked element (`al()` in help.js) beat two rounds of blind patches.
- A fixed element has `offsetParent` null: do not use it to ask "is it shown".
- After a rebase, word-diff against main: a "keep mine" resolution can undo a neighbour's change on the same long CSS line.
- No local Chrome (#694): CI is the only browser; download its artifact (`gh run download RUN -n comms-app-screenshots`) to see the PNGs.
