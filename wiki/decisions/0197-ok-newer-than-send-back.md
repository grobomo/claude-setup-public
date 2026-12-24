# 0197 An OK clears a send-back only when written after it (#2583)
<!-- Index: 0197 OK newer than send-back || accepted -->
Topics: workers

Status: accepted 2026-12-23. Part of #1728 (card F part a).

## Context
PR 2270 merged after a send-back: approved() in tools/route-prs took any pr-N-HEAD12.ok for the head as an OK, even one the auto-review wrote 2 s before the send-back.

## Options
- Compare the .ok mtime with the send-back time (chosen).
- Stop the auto-review from writing .ok (rejected: clean PRs would wait on the manager).
- A minimum .ok age (rejected: a slow send-back still loses).

## Choice
approved(x, since) is True only when the .ok exists and its mtime is newer than the send-back comment time.

## Why
Order matters, not only the head: the newest word wins. GitHub docs on reviews: "GitHub records the state of the diff at the point when a pull request is approved." An approval is tied to a moment, so a later send-back must beat it. Community check: the Reddit r/devops check found nothing on approval order.
