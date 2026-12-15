# Lesson: read the page before building a card; an earlier PR may have built most of it (#509)

Card #509 listed thumbnails, a busy text, error texts and a history count for /chat. Plan step 1 (#243 PR 1) had already built nearly all of it. Reading CHAT_JS first showed the real gaps: the 400 text ("max 5"), and the held-request browser tests plus screenshots. The change stayed small.

Also: browser tests here must not use `page.wait_for_function` (the page CSP blocks its eval; check CSP0 caught my first draft). Poll with `page.evaluate` in a loop (`until()` in take-screenshots.py).

Check: run the shell suite after editing take-screenshots.py, even though the browser part only runs in CI.
