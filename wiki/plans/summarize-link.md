# Plan: summarize a link with the receptionist (#220)

Status: draft 2026-12-12. The user: when I long-press a URL, offer to have the receptionist summarize its content.

## Facts (checked 2026-12-12)
- iOS Safari does not fire `contextmenu` on long-press (WebKit bug 213953). A page can only fake it with a touch timer.
- `-webkit-touch-callout: none` should hide Safari's own link menu (MDN), but one report says it does not on iOS 26.1 (Apple forums 808606). So our menu and Safari's may both appear.
- No quarantined web summarizer exists yet; `modules/agent-firewall/summarize-reddit-quarantined` is the pattern (code fetches, a tool-less Haiku summarizes, firewall scans both).

## Options for the gesture
A. Long-press (as asked): touch timer 500 ms + callout off; menu: Summarize, Open, Copy. Risk: Safari's menu still shows on iOS 26.
B. Tap a link -> small sheet: Open, Summarize, Copy. Always works; one extra tap to open a link.
C. No gesture: paste or say "summarize URL" in the receptionist chat. Works today-ish; least handy.
Recommended: A, with a 1-minute test on the user's phone first; if Safari's menu still shows, fall back to B.

## Server side (any option)
1. `summarize-url-quarantined URL`: same shape as the Reddit tool. Fetch with code (size and time limits, text only), Haiku with no tools summarizes, firewall scans raw text and summary.
2. Safety: only http/https; refuse private, loopback and VPN addresses after DNS lookup (stops the app being used to reach internal services, "SSRF"); no cookies; log each URL in the app audit log (#177).
3. The answer goes to the receptionist chat panel as a normal reply, wrapped as untrusted data.

## Tests
Fixture pages (good, huge, private IP, redirect to private IP); mutation: drop the private-IP check -> test fails.

## Research (rule 7)
- WebKit bug 213953; MDN -webkit-touch-callout; Apple forums 808606, 699147; Leaflet issue 6817 (touch-timer workaround).
