# Plan: bigger reply box (#179)
<!-- Index: Comment box grows with the text (#179) || live -->

Status: done 2026-12-11 (growing reply box shipped, #179).

Ask (#179, from #175): long comments are hard to edit; make the box taller or resizable.

## Research (rule 7)
- Reddit: r/webdev search found nothing on topic.
- Web: CSS `field-sizing: content` does this without JS, but reached Safari only in 26.2 and sources disagree ([Chrome docs](https://developer.chrome.com/docs/css-ui/css-field-sizing), [web-features](https://web-platform-dx.github.io/web-features-explorer/features/field-sizing/)). The JS way (height auto, then scrollHeight) is what [github/textarea-autosize](https://github.com/github/textarea-autosize) does and works everywhere.

## Choice
No library, a five-line `grow()`: the box starts at 2 rows, grows with the text up to 40% of the screen, then scrolls. It runs on typing, focus, opening an issue with a draft, Reply/Edit and after sending. A hidden box measures 0, so then it keeps the CSS default. `resize:vertical` adds a drag handle where the browser has one.

## Tests
- GR1 (server strings); G3c unchanged.
- CI Playwright: 30 lines -> taller, at most 40% of 844 px; cleared -> back to the start height (screenshot 10a-tall-reply).
- Mutants: cap 90% and no input listener, both fail GR1.

## Undo
Revert the commit; restart comms-app.
