# Lesson: a fake web server for a real browser must send Content-Type, and its buttons must make an allowed request (#3403)
Topics: testing

The console runner's fake console passed with a stand-in browser but failed in real Chrome (#1731, #1501). It sent no Content-Type, and a page that starts with `<span` is not matched by the HTML sniff rules, so Chrome showed it as plain text and no `data-k` element existed. Its bare buttons also sent nothing on a real click; the stand-in POSTed a separate URL that the driver's net_allow would have aborted. Fix: send `text/html; charset=utf-8`, and put the buttons in a form that POSTs to the page's own URL and gets the same page back. Playwright waits for that navigation, so the server has recorded the click before `click()` returns (no race).

Check: when a stand-in browser replaces a real one, make the stand-in do exactly what the real one does (same request, same URL), not a shortcut.
