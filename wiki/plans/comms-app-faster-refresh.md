# Plan: list refreshes on any change (#171)
<!-- Index: List refreshes on any change, 5 s poll (#171) || live -->

Status: done 2026-12-11 (#171; choice B: 5 s poll, 10 s cache).
User: refresh on any event, not only by tapping.

Today: the page asks every 20 s; the server caches the GitHub list 20 s. So a change shows in 20-40 s, and only on the next poll.

Options (research below):
A. Server-sent events (SSE): server holds one open stream per tab and pushes "changed". Browser reconnects by itself.
B. Faster polling: page asks every 5 s (served from the server cache, cheap); server cache 10 s instead of 20 s. The page already redraws only when the list changed.

Choice: B.
- Our server is plain HTTP/1.1; each SSE tab holds one of the browser's 6 connections per site (community warning, below). Several app tabs could stall other requests.
- SSE needs a threaded server and keep-alive handling in http.server; B is two numbers.
- Changes mostly come from GitHub (my comments), which the server must poll anyway, so SSE would still lag by the server's poll.
- B: about 5-15 s instead of 20-40 s. Cost: up to 360 gh calls/h while a page is open (limit 5000/h).
- Revisit A after #183 (HTTPS; HTTP/2 lifts the 6-connection limit).

Research:
- MDN SSE: https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events/Using_server-sent_events
- WHATWG spec: https://html.spec.whatwg.org/multipage/server-sent-events.html
- web.dev: https://web.dev/eventsource-basics/
- Community (r/webdev, opinion): SSE beats polling for frequent updates; 6-connection limit on HTTP/1.1; polling simplest for infrequent updates.
  https://reddit.com/r/webdev/comments/149bjod/
  https://reddit.com/r/webdev/comments/q6rwkh/
  https://reddit.com/r/webdev/comments/17qw75a/
- Existing projects (github search): alexwlchan long-poll livereload, rauschma SSE gist, httpwatcher, python-livereload: all dev-reload tools, none fits.

Tests: interval 5000 and LIST_TTL 10 in the file. Mutant: old values.
Undo: put back 20000 and 20.
