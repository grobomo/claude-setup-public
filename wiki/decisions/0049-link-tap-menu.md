# 0049: tap a link for Open / Summarize / Copy
<!-- Index: 0049: tap a link for Open / Summarize / Copy (#220) || accepted -->

Status: accepted 2026-12-13 (the user chose B on #220). Plan: [summarize-link.md](../plans/summarize-link.md).

## Context
The user asked to long-press a URL and have its content summarized. iOS Safari fires no `contextmenu` on long-press (WebKit bug 213953), and `-webkit-touch-callout: none` may not hide Safari's own menu on iOS 26 (Apple forums 808606).

## Options
A. Long-press with a touch timer. Safari's own menu may still show.
B. Tap a link -> small menu: Open, Summarize, Copy. Always works; one extra tap to open.
C. No gesture: paste the URL in the receptionist chat.

## Choice
B, built in the todo app (issue comments and body) and on the receptionist page. Long-press stays a later phone test.

## Why
- B works on every phone browser with no timer tricks; the cost is one tap.
- The summary comes from the quarantined summarizer (decision 0033): the receptionist never sees page text.
- Off switch: `SUMMARIZE_LINKS=0` gives plain links again and makes the API answer 404.
