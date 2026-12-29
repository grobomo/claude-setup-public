# Lesson: when a page rule is "same on every page", test every page in a real browser and measure, do not drop the part that did not fit (#3978)
Topics: comms-app testing

Part 1 of #3913 passed `theme=False` for the list because the button wrapped the row at 390 px, and shipped. The review rightly called that an exception nobody approved. Fix the CSS (a compact button), then add a browser check that measures the row (one line, no overflow, left of "?") and taps home and theme on every page. When the local browser cannot run (#694), CI take-screenshots is the browser: push, then read its PNGs. Move shared constants (the dark palette) into the shared module so a page cannot drift.

**Lesson:** do the pixel sum before a CSS tweak. CI measured home ending at 140 px and the theme button at 184 px (44 px wide) at 375 px, leaving about 135 px for icons that need about 139, so the icons wrapped. Two blind font/padding tweaks saved too little. Give the button an explicit width and min-width (a generic min-width cannot beat it) and shrink the biggest item (home).

**Lesson (#1012):** a shrinkable home link with overflow/ellipsis gave a 2-rect title in CI at 375 px, though the buttons fit (right edge 307 of 375). Make the item that must stay one line `white-space:nowrap; flex:none` and get the width from the other items (an icon-only theme button). Do not let the title give way. Read the CI numbers of the check that failed, not the earlier one.
