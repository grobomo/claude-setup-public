# Lesson: when a full row has no room for one more control, put it in a row below that already has the same size, so nothing else moves (#4227)
Topics: comms-app

PR 3583 squeezed a theme button into the list's title row at 375 px. Every squeeze (icon only, nowrap, smaller font) changed that row's width or height in the CI browser, and two checks that never mention the button failed: "?" over #new (#281) and rows not above the screen (#196).

The #links row under the title already holds 44 px tap targets. A button styled the same (min-height and line-height 44 px, same font) adds width there but no height, so the title row and the sticky offsets keep their size.

- Rule: before fitting a control into a crowded row, look for a neighbour row whose items have the same box size. Add it there, and give that row the same right padding as the title row so it wraps before the fixed "?".
- Test it by geometry in the browser test (no overlap with #new, "?", home, first row), not by eye.
