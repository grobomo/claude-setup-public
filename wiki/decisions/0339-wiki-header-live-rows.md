# 0339: The wiki header reads the same live rows as the list (#4811)
<!-- Index: 0339 Wiki header live rows || api/usage, api/status, api/p0 from the wiki page, no static rows -->
Topics: comms-app

Status: accepted.

## Context
Card #4811 (review of PR #4283, card #4805) asks the wiki page to carry the list's top block: the status row (usage text, alarm chip), the P0 bar and the chat icon, from one shared code path, with a test that the two headers match. The wiki is static HTML from modules/wiki-viewer/render-wiki-as-html.py, so it needs a way to get the row contents. The manager's answer on the card chose the option below.

## Options
- a) Static rows written at render time. No requests, but the text goes stale between renders and would not match the list.
- b) The wiki page calls the same live requests as the list: api/usage, api/status, api/p0.

## Choice
b). The app serves /wiki/ on the same origin behind the same login cookie (gate() in modules/comms-app/serve-comms-app.py, default deny), the wiki CSP already has connect-src 'self', and these GET requests need no header token. header.js (page_header.HEADER_JS) fetches them relative to the #home link.

## Why
Live rows stay current and match the list by construction; the shared JS (page_header.TOP_JS: hdrUrow, hdrP0) and markup (USAGE_ROW, CHAT_SVG) are used by both pages. tests/test_wiki_header_behavior.py checks the wiki row text equals the list's in a browser.
