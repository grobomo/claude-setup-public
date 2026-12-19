# Plan: secretary for several repos + 6-hourly GitHub review
<!-- Index: Secretary: several repos + 6-hourly review -->

Status: done 2026-12-07 (parts A, B, C built: repos.conf, review-due + github-review-report, remind). Cards: #66.

Date: 2026-12-07. Card: #66; the user asked for both parts.

## Why

1. User comments on #6 and #7 (2026-12-06 21:49 CST) were never
   answered: they came in before the secretary's first run, and its
   first run deliberately skips older activity. Nothing swept them up.
2. Some issues stayed open after their work was done (#9, #23, #36).
3. The user will create a second repo for a new project. The secretary
   reads one repo (REPO in board.env). Items from two projects must
   never be mixed up: a reply posted to the wrong repo, or work done in
   the wrong folder.

## Part A: several repos, kept apart

- **Which repos.** Config file `~/.config/claude-setup/repos.conf`
  (untracked; real names never go in the repo), one line per repo:
  `OWNER/NAME  /path/to/local/folder`. The board repo is added on
  first run. Repos created on GitHub after the secretary starts are
  found automatically (`gh repo list`, every 30 min) and queued as a
  "new repo" item; older repos are only watched if listed (the account
  may hold unrelated old repos).
- **Separation.** Every item stores its repo. `next` prints
  `REPO OWNER/NAME  folder: PATH` first; `done` posts the reply to that
  item's repo only. Per-repo `since` marks. Item keys include the repo.
- **New repo item.** Says: new repo found, no local folder yet; ask the
  user where it lives / what it is before working on it. Its `since`
  starts at the repo's creation time, so its first issues are not lost.
- **Rule for Claude** (in the item text): work on an item only inside
  its repo's folder; never carry changes across projects.

## Part B: deep review every 6 hours

- A user systemd timer (the scheduler this server already uses
  instead of cron; `systemctl --user list-timers`) runs
  `secretary review-due` at 00:00, 06:00, 12:00, 18:00. That queues ONE
  local item "deep GitHub review" (no duplicate if one is waiting).
- No second Claude is started for it: the running session takes it
  like any item (two Claudes froze the server, 2026-12-07).
- `tools/github-review-report` does the mechanical part for every
  watched repo, so the review costs few tokens:
  - open issues whose last comment is the user's (unanswered), with
    no age limit (catches pre-baseline comments like #6/#7);
  - open issues with no activity for 3+ days (stale candidates);
  - cards "Waiting on user" where the user has since commented;
  - closed issues with a user comment after closing.
- Claude then replies, closes what is finished (always with a reason),
  and refreshes outdated cards. Checklist: wiki/howto/github-review.md.

## Tests

- Fake gh with two repos: items carry the right repo; a reply goes to
  its own repo; a new repo is detected once; per-repo since.
- Migration: an existing single-repo DB keeps its items (repo filled).
- review-due: queues once, not twice; report finds unanswered/stale.
- Break-it for each.

## Order

1. Part B report + timer (needed now; small).
2. Part A (larger; DB change with migration).

## Part C: reminders (user asked on #6, built 2026-12-07)
`secretary remind #6 2026-12-10 "review SELinux denials"` (or
OWNER/NAME#N; time YYYY-MM-DDTHH:MM, server local; date alone =
09:00). The item is stored now with a `due` time; next, watch and
status ignore it until then, so it survives restarts. A `[claude]`
note on the issue records it, so a lost DB still leaves a trace.
`secretary reminders` lists pending ones; status adds
`reminders N` at the end (parsers use sed patterns that allow it).
A due reminder's age counts from its due time, so the heartbeat's
queue-age check does not alarm on a reminder set days ago.
Tests: tests/test_secretary_remind.sh (15, break-it: dropping the due
filter fails 4).
