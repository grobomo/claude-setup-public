# Plan: comms web app (phone todo list for GitHub issues, #74)
<!-- Index: Comms web app (phone todo list for issues) || #74 -->

Status: done 2026-12-08 (#74; the WireGuard block #75 is lifted, app is live). Answers (user, #74): token on the server; question markers OK; comms repo only; start now, token-efficient.

## What it shows
- List: open issues of the comms repo, most important first (board
  column Now > Waiting on user > Next > Inbox > rest; then P label,
  then newest activity). Title only + red dot = waiting for the user.
- Red dot: the newest comment is Claude's ([claude]) and asks
  something (marker below), or the card is in "Waiting on user".
- Tap: modal with the newest comment; scroll up = the 5 newest;
  "view more in GitHub" link on top.
- Answer: buttons from the marker, plus a text box. Submit posts the
  comment straight to the GitHub API as the user (no [claude] mark),
  so the secretary picks it up like any GitHub comment.

## Question marker (in Claude's comments, invisible on GitHub)
`<!-- ask: yes|no -->` or `<!-- ask: a) keep|b) noindex|c) private -->`.
A button posts its text (e.g. "yes" or "b) noindex").

## Build
- One Python file, stdlib only (http.server, subprocess -> `gh api`,
  which already holds the token: nothing new to store).
- Listens ONLY on the WireGuard address 10.66.66.1:8080; refuses if
  that address is missing. User systemd service.
- POST only with a same-origin check (Origin header) + a per-page
  token (CSRF). Static HTML+JS from the same file; CSP self only.
- Tests: fake gh (list, comments, post), sort order, red dot, marker
  parsing, CSRF refusal, never binds 0.0.0.0.
