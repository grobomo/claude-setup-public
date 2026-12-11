# Plan: text size slider, pinch-zoom blocked again (#182)

Ask (user, #182, 2026-12-11): "I don't like the pinch zoom can you block it again? But maybe add a text size slider in settings?"

## Research (rule 7)
- Common pattern (GitHub/CodePen, not official docs): a range input sets the root font size on `input`, saves it in localStorage, and reapplies it on load ([gist](https://gist.github.com/daformat/9cecc51a5250fa3ce69ff01aa3b93fe9), [DEV](https://dev.to/preetsuthar17/font-size-slider-5kf)). A few lines; no library.
- Reddit (community opinion, [r/webdev](https://reddit.com/r/webdev/comments/1y1r8ev/)): iOS Safari zooms into any text box whose computed font is under 16 px. Smaller text would trigger it, so text boxes get `font-size:max(16px,1em)`. Also: avoid `maximum-scale=1` (blocks zoom on Android).

## Choice
- Pinch-zoom: back to `touch-action:pan-y` (the state before f421bff). The viewport tag stays without `maximum-scale`.
- Slider `#textsize` (13-23 px, step 1, default 17 = today's size) in both settings dialogs (list and chat). The shared `top.js` (list, chat, sketch) applies `localStorage.textsize` to `body` font size; the app is sized in em, so everything scales.
- Text boxes: `max(16px,1em)` so iPhone never auto-zooms.
- Range input at least 44 px tall (phone-first tap target).

## Tests
- TS1 slider in both settings; TS2 top.js applies and saves; TS3 16 px floor on text boxes; PZ1 updated (no pinch-zoom).
- CI Playwright: set 14, reload, body is 14 px, search box at least 16 px.
- Mutants: no apply on load (TS2 fails); floor removed (TS3 fails).

## Undo
Revert the commit; restart comms-app. Saved sizes stay in the browser's localStorage (harmless).
