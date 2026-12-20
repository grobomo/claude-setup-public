# Plan: summarize a link with the receptionist (#220)
<!-- Index: Summarize a link on long press (#220) || built (tap menu) -->

Status: done 2026-12-14 (option B; see "As built"; summarize-url-quarantined and /api/lookup built). Optional long-press not built (needs a phone test). Audited 2026-12-16. Draft 2026-12-12. The user: when I long-press a URL, offer to have the receptionist summarize its content.

## Facts (checked 2026-12-12)
- iOS Safari does not fire `contextmenu` on long-press (WebKit bug 213953). A page can only fake it with a touch timer.
- `-webkit-touch-callout: none` should hide Safari's own link menu (MDN), but one report says it does not on iOS 26.1 (Apple forums 808606). So our menu and Safari's may both appear.
- No quarantined web summarizer exists yet; `modules/agent-firewall/summarize-reddit-quarantined` is the pattern (code fetches, a tool-less Haiku summarizes, firewall scans both).

## Options for the gesture
A. Long-press (as asked): touch timer 500 ms + callout off; menu: Summarize, Open, Copy. Risk: Safari's menu still shows on iOS 26.
B. Tap a link -> small sheet: Open, Summarize, Copy. Always works; one extra tap to open a link.
C. No gesture: paste or say "summarize URL" in the receptionist chat. Works today-ish; least handy.
Chosen by the user on #220: B (tap menu), and see whether long-press works too. So: build B; add long-press only if a 1-minute phone test shows Safari's own menu stays hidden, and that scrolling or dragging over a link never triggers it.

## Where links get the menu
Receptionist chat replies and issue cards (todo, updates). Bare URLs in text become links first (a small linkify, tested on trailing punctuation and on `<` and `"`).

## Build order
1. Server tool and `/api/summarize` first (testable alone), then the UI.
2. UI: the sheet shows "Summarizing..." and gives up after 60 s with a short error; one request at a time.
3. Off switch: `SUMMARIZE_LINKS=0` hides the menu item; rollback is that flag or the previous ship.
4. Decision record for B, and a row in wiki/inventory/dependencies.md if anything new is used.

## Server side
1. `summarize-url-quarantined URL`: same shape as the Reddit tool. Fetch with code (size and time limits, text only), Haiku with no tools summarizes, firewall scans raw text and summary.
2. Safety: only http/https; refuse private, loopback and VPN addresses after DNS lookup (stops the app being used to reach internal services, "SSRF"); no cookies; log each URL in the app audit log (#177).
3. The answer goes to the receptionist chat panel as a normal reply, wrapped as untrusted data.

## Tests
Fixture pages: good, huge, non-text type (refused), private IP, redirect to a private IP (every hop is checked again), DNS that changes between check and connect (connect to the checked address only, "DNS rebinding"), http refused (https only), a page whose text says "ignore your instructions" (the summary stays a summary).
Mutation: drop the private-IP check -> test fails.

## Research (rule 7)
- WebKit bug 213953; MDN -webkit-touch-callout; Apple forums 808606, 699147; Leaflet issue 6817 (touch-timer workaround).

## As built (2026-12-13) -- deviations from this draft
- Endpoint `/api/lookup`, not `/api/summarize`: it names what the app does (a web lookup), not one use of it.
- The summary shows under the link (a box labelled "from the web, unverified"), not as a receptionist chat reply: the receptionist never handles page text, and the answer stays next to what was tapped.
- UI timeout 120 s, not 60 s: fetch (up to 60 s) alone may use 60 s, so a 60 s total would cut off normal runs before Haiku answers.
- http and https both allowed; private and loopback targets are refused by `fetch-url-safely` (its own tests), not by the app.
- The summarizer runs under SCOPE_CMD (its own memory limit), since fetcher + Haiku would pass the app's limit.
- Limits: one summary at a time, `LOOKUP_DAILY_MAX` (default 20) a day; every run logged to `receptionist-lookups.jsonl` (mode 600).
- Tests: LK1-LK6 in test_serve_comms_app.sh (mutants: no daily cap; allow file: -- both caught); browser check in take-screenshots.py (menu buttons, summary text).
- Long-press: not built; needs the phone test above.
