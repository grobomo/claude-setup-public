# Lesson: give a chip a minimum width; never wrap text with overflow-wrap:anywhere (#680)

A chip with `flex:1 1 0; min-width:0` shrinks to whatever the buttons leave. Paused, that was a narrow column, and `overflow-wrap:anywhere` then split "ROUTE_ENABLED" mid-word. Fix: a real basis (`flex:1 1 12em`), `flex-wrap` on the row, the full row (`flex-basis:100%`) when the row carries more, and `overflow-wrap:break-word` (breaks only a token longer than the whole line).

Check: open the app at 390 px while paused; every chip line ends at a word boundary. A source test pins the CSS; the screenshot script asserts the layout.
