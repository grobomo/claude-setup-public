# Plan: Updates feed with an "account manager" (#233)
<!-- Index: Updates feed with an account manager (#233) || approved, building -->

Status: waiting on user: step 4, the user trying the feed (#233). Steps 1-3 built 2026-12-12 (UF1-UF7; checked 2026-12-14). The user approved building it ("Sounds good build it"). The user wants Slack-style update cards: one per issue that changed, short summary, similar ones grouped and cleared in bulk; swipe right opens the issue, swipe left dismisses and marks it read.

## Facts (checked 2026-12-12)
- L1 runs once per new issue and keeps no memory (#233 thread). Its budget is 20 runs/day, so the feed gets its own job and budget.
- The app already has: a pull-down `swipe()` for sheets (serve-comms-app.py, #91), a recents list with paging (`/api/recent`, #234), and `unseen_updates(sid)` for the chat.
- Community (r/UXDesign, via quarantine; opinion, not docs): hidden gestures are fine only if they never block the main path, because users miss them. So every swipe also needs a visible button.

## Design
1. Read state: `updates-read.json` maps issue -> last comment id the user has seen in the feed. "Changed" = a comment newer than that, from anyone but the user.
2. Account manager: a Haiku with no tools. Input is the new comments of one issue (as untrusted data). Output is one line (what changed, what I need from you) plus a group tag: needs-you, ready-to-test, shipped, fyi.
   - It runs only when the user opens Updates and an issue has unsummarized changes. Each summary is cached by comment id. Budget: 40 summaries/day; past that, show the raw first line.
3. Page: Updates, reached from a bell in the bar under the title, next to the recents clock (built 2026-12-12; it shares the clock's CSS rule, so #215's one-rule idea still holds and both views sit in one place). Groups in this order: needs-you, ready-to-test, shipped, fyi. Each group has a "Clear all".
4. Cards: swipe right opens the issue sheet; swipe left marks it read, with an Undo toast for 5 s. The same actions appear as visible buttons (Open, Done).
5. Audit: each clear is logged in the app audit log (#177).

## Steps
1. Read state plus `/api/feed` and `/api/feedread` (no LLM yet: raw first line). Tests.
2. The page, swipe plus buttons, Clear all, Undo. CI screenshots.
3. The account-manager summaries, cache and budget. Mutation check: drop the cache -> the test that counts runs fails.
   - Built 2026-12-12: `POST /api/feedsum` runs `claude -p --model haiku --tools ""` once per card, cached in `feed-summaries.json` (mode 600, newest 300) by "issue:last reply id". `FEED_SUMMARY_BUDGET` (default 40) runs a day; a run counts before it starts. The page asks one card at a time and stops at the budget (429). Mutation check done: without the cache, UF6 fails. One real Haiku run returned valid JSON in 1 turn.
4. Screenshots on #233; then the user tries it. Waiting on the user; nothing left to build for #233 unless the trial finds a gap.

## Phases (each one worker-ok card, in this order)

1. Read state, `/api/feed`, `/api/feedread` (built: #233).
2. The page: bell, cards, swipe, buttons, Clear all, Undo (built: #233).
3. Account-manager summaries, cache and budget (built: #233).

Not in this list: step 4 (the user tries the feed on the phone). A card follows only if the trial finds a gap.

## Not in scope
- Marking GitHub's own notifications read. That needs a token with the notifications scope, which is a security-boundary change; ask separately if wanted.

## Research (rule 7)
- Reddit r/UXDesign "swipe gestures discoverability" (quarantined summary; r/userexperience returned nothing).
- Web: Discord feedback 360052011733 (swipe to mark read), Samsung community (dismiss a whole group), Wikimedia Phabricator (bulk read/unread with an undo snackbar). The only GitHub hit was flutter_local_notifications #2300 (grouped notifications, not a reusable app), so nothing to reuse.
