# Plan: major updates, twice-daily digest, outage push (#1147)
<!-- Index: Major updates digest, Major level, outage push (#1147) || approved, building -->

Status: phase 1 built in #1153. Approved by the user on #1147 (2026-12-17: "1 + 2 at 08:00/18:00", "And 3"). Phase 4 (auditor) waits on the user's pick on #1147.

## Goal

The user can't keep up with the activity in the app. They want design decisions, outages and other significant events, without the routine noise (worker PRs, merges, card moves).

## Facts (checked 2026-12-17)

- Updates (wiki/plans/updates-feed.md, #233) already groups each changed issue as needs-you, ready-to-test, shipped or fyi, through a Haiku summary with a budget of 40 a day. There is no notion of "major" and no filter.
- A channel-agnostic push hook already exists: modules/security/totp/approve.py runs the root-owned `/etc/claude-approve/notify` command with the message on stdin. Nothing is configured; the channel (ntfy or web push) is the open question 1 of wiki/plans/totp-approval.md. Phase 3 reuses that hook and that question.
- The comms app has no service worker or web manifest (grep of serve-comms-app.py for serviceWorker, manifest: no hits).
- Updates items come from secretary outbox rows (`feed_items()` in serve-comms-app.py), tagged by a body regex (`feed_group()`). They carry no labels or columns.
- Decisions live in wiki/decisions/NNNN-*.md (103 on main); a new file on main = a new decision.

## Definition: "major"

An event is major if it is one of:
1. A new decision record merged to main (link to the record).
2. An outage or alarm: a P0 card opened or closed, a failed deploy, a failed gsu run, CI red on main, a security-guard alert.
3. Needs you: a card that entered Pending approval or Waiting on user.
4. Shipped: a user card that reached Verify or Done (title only, grouped).

Everything else (worker PRs, merges of worker cards, router notes, card moves) is routine.

One shared rule table (event kind -> major or routine), deterministic, no LLM, used by phases 1 to 3 so they never disagree. Two input adapters feed it: board and state-file events (digest, push), and outbox rows (Updates feed; the row's issue is looked up on the board for labels and column, cached).

### Event sources (the worker confirms each reader)

- new decision: git log of main, wiki/decisions/NNNN-*.md added (not README; superseding = new file)
- P0 open/close: the P0 file, `read_p0()` in tools/board
- failed deploy: STATE/deploy-alarm.txt
- failed gsu run: STATE/sudo-audits/*.md, a step FAILED
- CI red on main: `gh run list -b main`, conclusion failure
- security alert: /var/lib/claude-guard/root-scan.json, guard alerts
- worker alarm: STATE/worker-alarm.json
- needs you: board: entered Pending approval / Waiting on user
- shipped: board: user card entered Verify or Done

STATE = ~/.local/state/claude-setup. A source that cannot be read is listed in the digest as "could not read X", never skipped silently.

## Phases (each one worker-ok card, in this order)

1. Digest. `tools/post-major-digest` runs from a user systemd timer (module folder, unit files and installer like modules/claude/daily-reflection; `OnCalendar=*-*-* 08,18:00:00 America/Chicago`, `Persistent=true` for missed runs) at 08:00 and 18:00 America/Chicago. It collects the major events since the last digest (state file with the last run time), and posts one comment, sections in the order needs you, outages, decisions, shipped, at most 38 columns in any code block. Posted with secretary say on one fixed "Digest" issue on BOARD_REPO, so it shows in the app and on GitHub. An empty window posts "Quiet: nothing major since HH:MM". Tests: fixture board + fixture git log -> exact digest text; DST test (a summer and a winter date); a missed run (server down at 08:00) covers the whole gap at the next run.
2. "Major" level in Updates. Digest comments themselves are routine in the feed (else they show up as new cards twice a day). The feed tags each card with major or routine (same classifier). The page opens on "Major" by default; an "All" toggle shows everything, and the choice is remembered on the phone. A routine card never hides a needs-you card. Tests: API test for the tag; CI screenshots of both levels at 390 px (light and dark).
3. Phone push for outages and P0 only. Reuses the notify hook of #249. Blocked on the channel choice (totp-approval.md open 1: ntfy or web push), which goes to the user as a setup approval (new app/account, a secret topic). The manager refreshes that research (rule 7) and writes the ADR; then one build card sends class 2 events through the hook. Only class 2 events push; at most one push per event; a rate limit (for example 6 an hour) with one "and N more" push. Secrets (keys, topic names) live in untracked config, never in the repo. The user approves any new account or key.
4. (User picked "auditor" on #1147, 2026-12-17; built in #1156, modules/claude/audit-manager-day.) Daily read-only auditor: a fresh session checks the last 24 h of manager work against plans, rules and memory, and adds its findings to the 18:00 digest.

## Paperwork

ADR 0105 (this design). Plan and ADR in wiki/README.md. The timer gets a server changelog row when installed.

## Risks

- Too many "major" items makes the digest noise again. Check: after 3 days, count items per digest; over 15 means the definition is too wide.
- A digest timer that fails silently. The digest run writes a last-success time; the session-facts hook shows it, and a run older than 13 h is an alarm.
- Push spam during a long outage: the rate limit and "one push per event" cover it.

## Done when

The user gets a digest at 08:00 and 18:00 CT, Updates opens on Major, and an outage reaches their phone within 5 minutes, with no routine item pushed.
