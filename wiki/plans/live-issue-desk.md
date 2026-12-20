# Plan: live issue desk (#1320)
<!-- Index: Live issue desk (#1320) || planned; a Claude answers at once while the user has the issue open -->

Status: planned 2026-12-18 (#1320, decision 0117).

## Goal

While the user has an issue page open in the todo app, a Claude answers each new comment on that issue within about a minute, like a live chat. A quick fix (for example restaging a gsu plan) is done at once. Anything bigger gets a short "noted, queued at position X" reply. The card's priority does not change unless the user asks. When the page closes, the desk ends.

User words (#1320): "reserve a worker to start immediately replying to whatever I send in chat ... as long as I keep the issue details page open ... even if the reply is just 'got it, will make a note for later' ... quick solutions like resetting gsu plan should be done immediately".

## Design

Presence (who is watching what):
- The open issue page polls `liveIssue` every 5 s (serve-comms-app.py `setInterval(liveIssue,5000)`); it skips a tick while hidden, loading, or a menu is open. Only this poll marks presence: it adds `?watch=1`; the server records `N -> now` in `watching.json` (state dir, atomic write) only for requests with that marker. Card opens and how-to previews (same route, no marker) do not count.
- A card counts as watched while its last marked poll is under 45 s old (about 9 ticks; tolerates a menu left open briefly; common practice is a cutoff of 2-3x the heartbeat, here longer because ticks are skipped on purpose).
- `tools/watching` prints the watched cards. It is the one reader of the file.
- All app routes sit behind the login gate (`do_GET`: `LOGIN.enabled` -> `self.gate(p)`), so presence cannot be set from outside.

The desk (who answers), decision 0117:
- Its own short-lived Claude session per watched card, not one of the four builders (keeps every builder busy; a builder mid-turn cannot answer within a minute).
- `tools/run-live-desk`, a systemd user service, loops every 5 s. For the watched card it reads new comments straight from GitHub (one `gh api` call per tick, only while a card is watched). The secretary syncs only every 2 min, too slow for a 60 s target.
- Only comments by the user (the comms-people owner login, same rule the secretary uses for "user" items) go to the desk. Other authors are ignored by the desk.
- First comment: `claude -p` with the card text, the comment and the desk prompt; the session id is stored per card. Later comments in the same visit: `--resume` that id. A lock per card: a comment that arrives while the session runs waits for it to finish, then goes in one resumed turn.
- The desk session is a worker-rights session (worker tools and hooks), model sonnet, at most 10 turns per message. It treats comment text as the user's message on that card only, never as rights.
- It replies through `tools/secretary say`, then marks the matching secretary item done (`secretary done N --quiet` or a new `secretary taken N`), so nobody answers twice.
- Quick fix: done at once if under 5 minutes, reversible, and no security-boundary change. Restaging a gsu plan is such a fix: the desk runs the same restage script the manager uses (`sudo-plan` staging, not running gsu). Else: "noted; card is at position X in Queued" plus a note on the card. Priority changes only when the comment asks.
- Decisions and boundaries (approve, decide, stop, secrets, sudo runs): the desk replies "passing to the manager now" and files a secretary item of a new kind `desk-urgent`, which `urgent()` counts, so the manager wakes at once.
- One desk at a time. If the user opens another card, the old desk gets 2 minutes grace, then its session id is dropped; the new card starts a fresh session at once (the old one does not block it).
- Cost: a daily cap on desk turns (DESK_DAILY_TURNS, default 60); at the cap the desk replies once "desk is off for today, queued normally" and stops. The usage-pace rule applies like any worker.

App:
- The issue page shows "Live: desk is here" / "desk is typing" from a separate light endpoint `/api/desk-status?n=N`, polled with the same tick, not from the cached issue payload (that would force a redraw on every change).

## Phases

1. Presence (built: #1324): `liveIssue` adds `?watch=1`; the route records watching.json (atomic) only with the marker; `tools/watching` lists cards seen in the last 45 s. Tests: marked poll records; unmarked open and how-to preview do not; 46 s old not listed.
2. Desk fetch and filter (built: #1328): `tools/run-live-desk --once` reads new user comments on the watched card from GitHub (since the last seen id), ignores other authors, prints them. No Claude yet. Tests with a stub gh: new comment listed once; bot or other author skipped; no watched card -> no API call.
3. (built: #1335) Desk session: `--once` starts or resumes the per-card session with a stub claude; lock per card; switching cards drops the old one after 2 min; daily turn cap. Tests: first starts, second resumes same id, busy -> batched, switch, cap reply.
4. (built: #1327) Secretary link: `desk-urgent` kind counted by `urgent()`; `secretary taken N` (or done --quiet) so the normal route skips items the desk answered. Tests: urgent count rises; a taken item is not handed by `next`.
5. Desk prompt and quick fixes: prompt file (reply rules, quick-fix rule, gsu restage, pass-to-manager list). Tests: prompt static checks; a stub run of "restage the gsu plan" calls the restage script. (built: #1330)
6. Service and badge: systemd user unit for the loop; `/api/desk-status` and the badge. Tests: unit file lint; static check of the badge code; status JSON shape.
7. Deploy and measure: enable the service; 3 real chats; log reply time per message; target median under 60 s. Lesson and a README line.

## Tests of the whole

- Open an issue in the app, comment "ping": a reply comes within 60 s.
- Comment "restage the gsu plan": the desk restages it and replies within 60 s.
- Comment "approve the deploy": the desk replies "passing to the manager now" and an urgent item appears.
- Close the page: no desk reply to a comment made 3 minutes later; the normal route handles it.

## Risks

- Token cost: a chatty session burns turns. Limit: 1 desk, 10 turns per message, sonnet.
- Two answers (desk and builder): the builder does not reply to items the desk took (the item is done).
- Presence spoof: all app routes are behind the login gate; watching.json only changes who answers, never rights.
- Prompt injection: only the user's own comments reach the desk; it acts on that card only.

## Sources

- Heartbeat intervals 20-30 s, offline after 2-3 missed: https://www.back4app.com/glossary/presence-online-status/ and https://docs.social.plus/social-plus-sdk/core-concepts/presence-state/heartbeat-sync
- TTL key per user, no cleanup job: https://sharief007.github.io/dev-docs/design-concepts/specialized/presence-system/
- Reddit (via summarize-reddit-quarantined, r/webdev): no on-topic threads found.
