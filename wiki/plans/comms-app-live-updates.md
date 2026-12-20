# Live updates in the todo app
<!-- Index: Live updates in the todo app (#126) || building -->

Status: done 2026-12-10 (#126, polling every 20 s).

## Problem

New comments, list changes and approve buttons show only
after a manual reload.

## Options

1. Polling: the page asks the server every N seconds.
2. Server-sent events / WebSocket: the server pushes. GitHub
   does not push to this server (no public webhook endpoint;
   access is WireGuard-only), so the server would still poll
   GitHub. More code, same GitHub cost.

Choice: 1, polling every 20 s, only while the page is visible.
The chat page already does this (`setInterval(poll,20000)`).

## Design

- `live()` every 20 s, and at once when the page becomes
  visible again (back from approving on GitHub).
- List, usage, approve buttons: refetched; the list redraws
  only if its JSON changed.
- Open issue: refetched; re-rendered only if changed. Scroll:
  at the bottom -> follow new comments; else stay in place.
- Skipped while a "..." menu, an edit or a picture preview is
  open (a redraw would close it).
- Server: approvals cached APPROVALS_TTL (20 s), like the list
  (LIST_TTL), so several open tabs do not multiply calls.

GitHub cost while visible: about 2 list calls + 1 per approve
repo + 2 issue calls per 20 s, well under the 5000/h limit.

## Tests

- Static: `live()` set on an interval and on visibilitychange,
  checks document.hidden, compares before redrawing.
- Server: two approvals calls within the TTL = one gh call
  (GH_CALLS count); mutation: TTL 0 -> test fails.

## Sources

- REST rate limit, 5000 requests/hour for a user token:
  https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api
- Page Visibility API (document.hidden, visibilitychange):
  https://developer.mozilla.org/en-US/docs/Web/API/Page_Visibility_API
