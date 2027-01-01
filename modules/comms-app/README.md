# comms-app

Phone todo list for the comms repo's GitHub issues (#74, plan
wiki/plans/comms-web-app.md). Open issues; red dots (waiting
for you) on top by priority (#108), then the rest. Tap = newest 5 comments, answer buttons, text
box; answers go straight to GitHub (via `gh`) as you.

The + button opens the new-issue form. Its priority starts at Auto (#500): the issue is made with no Priority, and L2 (`tools/set-issue-priority`, plan wiki/plans/l1-auto-triage.md) fills it after triage. Pick P0-P4 to set it yourself.

The search bar above the list matches #n, title and issue text. The
list is cached 20 s on the server (any write or the refresh button
skips it), and the phone shows its last copy at once (#86).
After a refresh tap the cards drop in from above, bottom card first,
within 1 s; off when the phone asks for reduced motion (#133).

Pin icon (right of each open card): adds the `pinned` label (made on first use), so the pin follows you to any device. Pinned cards sit in a sticky block above the list; while you search, the pinned block hides and the search finds pinned cards in the list (#145). `tools/board list` sorts each column by priority, then pinned first (#145).

P0 button (#384, plan `wiki/plans/p0-all-hands.md` step 3; replaces Focus, #282, whose button sat too close to Send): the stop bar shows P0 after Stop all. Tap P0: pick mode, a red bar under the title says "Tap the card to make P0" with Cancel. Tap a card: it darkens for about 1 s, does not open, and `POST /api/p0 {"n": N}` runs (server below); the button reads "P0: #N" at once and goes back if the server says no (toast with the error). While P0 is set, the red bar reads "All hands: #N", plus a "P0 log" button that opens the manager's P0 action log card when `config/p0-log-card` holds its number (`log` in `GET /api/p0`, 0 if unreadable; env P0_LOG_CARD_FILE; #4627, decision 0319); the app reads `GET /api/p0` on every poll, so a reload or a server restart keeps it. Tap "P0: #N": a confirm, then `{"end": true}`. `/api/focus` is gone (404). The secretary dropped kind `focus` (#457): a focus item still queued shows with a one-line WARNING and closes normally. The p0 item title names the card with the repo (`P0 OWNER/NAME#N: all hands`, `P0 OWNER/NAME#N ended`), so `secretary done ID TEXT` posts TEXT on that card (the #427 ack, moved from focus). Tests: FO1-FO2, PU1-PU6 in `tests/test_serve_comms_app.sh`; `p0_mode` in `tests/take-screenshots.py`.

Assign button (#4322, plan on #3950): under P0. Tap: duration (15 min, 1 hour, 1 day, Until I end it, Custom up to 30 days), then workers (each shows its card and end time, or free), then tap a card (it does not open). `POST /api/assign {workers, n, until}` runs `tools/assign-worker` once per worker (n 0 ends; the only writer, decision 0124). The button always reads Assign. `GET /api/assign` returns cards with their workers and first runs `assign-worker --expire`, which ends assignments whose time passed; so a time limit is enforced only while the app is polled (a timer is a follow-up). It also returns `board`: up to 20 lines, one per worker, from `tools/assignments-board`, the read-only view of the single override list (decision 0315, #4454); `[]` when the tool fails (env BOARD_TOOL). One bar per card: `#N: a, b - until HH:MM`, End per worker, End all. Test: `tests/test_comms_app_assign.py`.

P0 all-hands, server side (#383, plan `wiki/plans/p0-all-hands.md` step 2; the button is step 3, above): `POST /api/p0 {"n": N}` stores N's current priority, sets Priority P0, writes `STATE_DIR/P0` atomically as JSON (`card`, `old`, `who`, `when`), clears `STATE_DIR/P0-release/*` (old files: since #555 the router ignores them, P0 has no release), and queues a secretary item of kind `p0` at P0. Only one P0: a new pick gives the replaced card its stored old priority back. The same card again changes nothing (so "old" is never overwritten with P0). `POST /api/p0 {"end": true}` sets the card to P1 (user, #379: not its old priority), then removes `STATE_DIR/P0` and the release files and queues a `p0` "ended" item; if the P1 write fails, nothing is removed, so a retry works. `GET /api/p0` returns the record or `null`. A partial failure (P0 set but not queued, old card not restored) is a 502 whose body names it. Tests: AH1-AH13 in `tests/test_serve_comms_app.sh`.

Unread only (switch above the first card, right side): shows only cards with a red dot, in the Now and pinned blocks too; "Nothing unread" when none are left. Saved per device (#209).

Recents (clock button, left of Unread only): issues you opened in the app or named as #N in a receptionist chat, newest first, 10 at a time, the next 10 when you scroll to the end, 100 at most. Kept on the server (STATE_DIR/recent-issues.json, mode 600), so every device shows the same list; GET /api/recent?page=K (#234).

Scrolling (#214): the title row, the wiki/sketch/chat links and the search bar stay on screen. Settings "Hide search bar while scrolling down" brings back the older behaviour (search shows again when you scroll up, #175).
Schedule (#193, #237): opens on a calendar view (1 h, 5-min rows); tabs switch to 5m, 30m, 6h, 12h, 24h, 72h, week, month, year or the old list. Each row lists the jobs due in that slot ("x12" = 12 runs), "later >" pages forward. Run times are the next run plus whole periods, so they are estimates (see [the plan](../../wiki/plans/schedule-calendar-view.md)).

Claude status (#132, #313): the Stop all / Resume button sits above the search bar (#322); under the search bar, one block per Claude (Manager, claude2..4). A busy one shows its last activity time, task and step ("Manager (14:05): #313 ..."); an idle one shows "idle since HH:MM" and a green Wake button ("P0 standby, idle since HH:MM" while the router heartbeat, under 10 min old, says `p0-standby`: P0 is on and no P0 part is free for that worker; #555, tests CS15p-CS15r). Wake (POST /api/wake) starts `claude-wake.service`, the unit claude-wake.timer runs, so there is one wake path: for the manager the app first writes STATE_DIR/wake-request, and `wake-idle-claude.sh` then types a wake line even with an empty secretary queue; a worker is woken by that run's router step (it starts a worker that has a worker-ok card; with no such card there is nothing to wake it for). After a tap the row shows what the router did (#826): "Wake sent, waiting for the router", then for 30 s "started #N", "no worker-ok card for NAME", "held: memory gate", "held: PRs wait for review", "paused" or "busy", read from the first router-heartbeat.json tick at or after the tap (the file the wake script copies into router-history.jsonl); the manager row only says "Wake sent". A remote worker with no status file shows its real idle time from the heartbeat "starved" list (once idle 5+ min), else "?". Tests: `tests/test_wake_result.py`, WK9-WK10. Refused while busy (409), during Stop all (503), and more than once a minute per Claude (429). Every tap is in the Activity log as "wake NAME" (plus the code when refused). Stop on a row (#330): every row has a red square X on its right. Tap -> "Stop NAME now?" -> POST /api/stop-one -> `tools/stop-all-claude --only NAME`. The row then reads "claudeN: stopped by NAME at Dec 16 2:31 PM" (#851: NAME = the login the tap came from, passed to the tool as --by and kept in the switch file; "manager" or "router" when a tool stops it; an old record with no name reads "stopped at ..."; time in America/Chicago, short) with a Resume button (POST /api/resume-one) and no Wake; the router, route-start and start-claude-work start nothing for that Claude (switch file STATE_DIR/STOP-ONE/NAME). A worker's run is stopped at once; the manager's session first waits for a running ship. Other Claudes keep working; Stop all is separate and hides the X. Tests: SO1-SO6 in `tests/test_serve_comms_app.sh`, O1-O11 in `tests/test_stop_all_claude.sh`, screenshots `7h-row-stop-button`, `7i-row-stopped`. Tests: WK1-WK7 in `tests/test_serve_comms_app.sh` (wake unit mocked by WAKE_CMD); browser check and screenshots `7f-wake-header`, `7g-wake-sent` in `tests/take-screenshots.py`.

Activity log (#283): newest 50 lines, older pages load as the end scrolls into view (`activity.js`, `GET /api/activity?before=CURSOR`; the cursor counts lines from the oldest, so new lines never cause repeats). "End of log" when nothing is left. Tests: AL10-AL12; browser step and screenshots `20c`, `20d`.

? menu (#241): besides Schedule it has "Activity log" and "Browser live view"; each is left out on its own page (checked by path, since both pages share one body class).

Review gsu plan (#563, plan `wiki/plans/563-swipe-review.md`): at the top of the bell menu, "Review gsu plan (N steps)" for the steps in `wiki/queue/N.steps` of the cards in Pending approval. One card per step with a Haiku line (`POST /api/gsu-sum`, no tools, cached per step, daily budget `FEED_SUMMARY_BUDGET`) and the exact command folded. Swipe up = approve and next, down = back, left = deny (text box, posted on the card), right = question (text box, posted on the card, and also sent to the receptionist chat: one chat thread per card, named with the card and the step text; the reply sets a red unread badge on the chat button, opening the chat shows that thread and clears the badge, `STATE_DIR/chat-threads.json`, `chat_threads.py`, `GET /api/chat-unread`, `POST /api/chat-seen`); each also has a button. The last card approves the plan only when every step is approved. Answers: `STATE_DIR/gsu-review.json`; env `GSU_QUEUE_DIR` overrides the steps folder. The app only picks steps: the run still needs `gsu` and a typed yes in the terminal. Shared deck: `deck.js`. Tests: `tests/test_gsu_review.sh` (GS1-GS22), browser steps in `tests/take-screenshots.py`.

Review Verify cards (#574): under it in the bell menu, "Review Verify cards (N)" for the open cards in the board column Verify (from the loaded list; lowest number first; a card you already sent "Good" on is left out). Same deck (`deck.js`, kind `VFK`). Each card shows the newest comment's "How to test" part. Swipe up = skip, down = back, left = problem (text box; posts "problem: TEXT"), right = comment: "Good, this can be closed" (green, first; same text as the list's check button), "I need help testing" (plus any typed text) or free text. Posts go through `POST /api/reply`, like the issue page. No server state. Browser steps in `tests/take-screenshots.py` (#574 block).

Needs groups (#582, decision 0069): "Needs approval" (card in Pending approval, or an open ask with `<!-- ask-kind: approval -->`, which tools/approval-queue writes) first, then "Needs decision" (any other open ask, or the Waiting on user column; the manager decides, the user may override). Each card is in one group; a comment with an approval ask counts as approval. Updates (bell) use the same two groups, but the bell number counts approval items only. An unread approval row has a bigger dot with a ring.

Group headers (Now, Needs approval, Needs decision, Queued, Pinned, ...): tap one to fold its cards away, tap again to show them. The header keeps the card count and a chevron (right = folded). Works with Enter or Space too; saved per device (#228).

Done issues (#161): Settings has two boxes. "Search finds done issues" (on by default) lets the search show closed issues; "Show done issues at the end of the list" (off by default) shows them in a Done section at the bottom. Closed issues are fetched when either box is on.

Alerts (#402, #1047): Settings -> "Alerts" opens `/alerts`: the newest comments (first line, time, `REPO#ISSUE`) of the fixed issues that the SSH and VPN login alerts post to, newest first, up to 50 in all, tap = the comment on GitHub. Read-only, behind the same login gate (also `GET /api/alerts`). The targets are `ALERTS_ISSUES=OWNER/REPO#N,OWNER/REPO#N` in the untracked `~/.config/claude-setup/comms-app.env` (the same `ALERT_REPO` + `ALERT_ISSUE` pairs as the login-alert env files); unset shows "Alerts not set". The old open-issues mode (`ALERTS_REPO`) is dropped: nothing posts alerts as issues. Per target it reads the issue (comment count), then the last page(s) of comments, since GitHub lists oldest first. Tests: AA1-AA3, screenshot `1047-alerts`.

Dev copy (#1436, #1293 phase 3b, plan `wiki/plans/versioning-and-releases.md`): `comms-app-dev.service` runs the same `serve-comms-app.py` next to today's app, with its own settings:

| Setting | prod (`comms-app.service`) | dev (`comms-app-dev.service`) |
| --- | --- | --- |
| env file | `~/.config/claude-setup/comms-app.env` | `~/.config/claude-setup/comms-app-dev.env` (`COMMS_REPO=OWNER/REPO`) |
| `PORT` | 8080 (default) | 8081 |
| `TLS_PORT` | 8443 (default) | 8444 |
| `STATE_DIR` | `~/.local/state/claude-setup` | `~/.local/state/claude-setup-dev` |
| `RECEPTION_DIR` (chat notes) | `~/.local/share/claude-setup/receptionist` | `~/.local/share/claude-setup-dev/receptionist` |
| `COMMS_ENV` | unset | `dev` |

With `COMMS_ENV=dev` a red "DEV vX.Y.Z+N" bar shows on top of the list and chat pages: `VERSION` plus the commits since the newest `v*` tag (all commits until the first tag exists). Without it there is no banner. Shared on purpose: the board and GitHub (same `COMMS_REPO`). Still shared until the state-split table of the plan is done: `comms-people.env`, `claude-wake.env`, the browser live dir. Install (the normal way: copy `comms-app-dev.service` to `~/.config/systemd/user/`; it is NOT enabled until the cutover, #1300).

Test: `tests/test_dev_app.sh` (both apps at once, separate state, a chat sent on dev is not on prod, banner only on dev).

Reachable only over WireGuard (modules/network/wireguard): it listens
on 10.20.30.1:8080 only (BIND), and refuses to listen on all addresses.

## First steps

```
C=~/.config/claude-setup
E=$C/comms-app.env
echo COMMS_REPO=OWNER/REPO > $E
U=~/.config/systemd/user
cp comms-app.service $U/
S="systemctl --user"
$S enable --now comms-app
```

Phone (WireGuard on): http://claude.internal:8080/
(name from dnsmasq, set up by modules/network/wireguard; #89)

Buttons: Claude ends a question comment with a hidden marker, e.g.
`<!-- ask: yes|no -->` or `<!-- ask: a) keep|b) hide -->`.

Which buttons show (#284): one rule table in `ask_rules.py`, used by the app and checked by `secretary say`. Open question -> its options; Claude spoke last saying it shipped / try it (or the card is in Verify) -> "ok tested it, it works" | "test failed"; a newer user comment or nothing to answer -> none. Tests: `tests/test_ask_rules.sh`. Commands (#440): the user runs none except `gsu`. `bad_commands` finds command lines (a ``` fence with no or a shell info string, in any text; "  cmd" lines in How to test steps); `secretary say`, `done` and `remind` refuse them, report-ask-answers counts them. Output or a diagram to read goes in a ```text fence.
The FIRST option is Claude's pick and is always the green button
(#69: "I expect the green button to match your recommendation").
Other options: "no"-like ones are hidden (comment box instead).
Several markers in one comment = several questions (#101): each
user answer after it moves the buttons to the next one, with
"Question 2 of 3" shown above them.
Verify cards get a green "Good, close it" button: one tap posts "Good, this can be closed" as your comment (api/reply), so Claude closes the card (#160). Inside a Verify issue, "Good, close it" is the first suggestion button, also next to open questions (#164).

Typed answers are kept in the phone browser (per issue) until sent,
also when sending fails; the page token is kept in a private file
(STATE_DIR/comms-app-token, 600), so a page opened before an app
restart still works.

Log: `journalctl --user -u comms-app` has one line per request:
`comms-app: GET /api/list 200 35ms` (method, path without query,
status, time; never bodies or the token, #103).

Authors (#190): every post starts with `[name] `, from the
poster's VPN address. Map in an untracked file:

    D=~/.config/claude-setup
    F=$D/comms-people.env
    L='COMMS_PEOPLE="ADDR=user1"'
    echo "$L" > "$F"

No map, or an unknown address: guest (#238: fails closed). A guest
cannot edit or delete any message. At start the app writes one
activity line per address whose name changed ("name: old -> new"),
so a renamed device has a visible cause. The nightly snapshot backs
up both names files (see modules/backup/config-snapshot). The details
view shows the name; you can edit only your own messages.

Tests: `tests/test_serve_comms_app.sh` (fake gh, 127.0.0.1; CI). It also runs `tests/check-app-css-tokens.py` (no raw colors outside tokens, #217) and `tests/check-worker-colors.py` (worker card colors pass contrast in light and dark, #265; reads the CSS from serve-comms-app.py, #952).

Approve buttons (#68): set in comms-app.env

```
APPROVE_REPOS=OWNER/REPO
```

(more repos: comma-separated, OWNER/REPO,OWNER/REPO2)
and the list shows "Approve: WORKFLOW" for each Actions run there
waiting for a required reviewer. It opens the run on GitHub; tap
"Review deployments" there (approving stays a GitHub login step).
In the iOS home-screen app (`navigator.standalone`), which opens links in its own view without the GitHub login, each run instead gets "Open in Safari: WORKFLOW" (an `x-safari-https://` link) and "Copy link", under the hint "Approve in Safari, paste the copied link in Safari, or use the GitHub Mobile app." (#4502). Copy link uses the shared copy helper, so it falls back to a selected text copy when the clipboard API refuses, and shows "copied" or "copy failed" (#4517). Test: `tests/test_approval_safari_link.py`.
Answer buttons (#101) hide and show your answer at once; on a
failed send the answer goes back in the reply box.

Sketch pad (#80 step 1): /sketch. Finger drawing (3 pen sizes, 5
colors, eraser, undo, clear) + optional note. Send commits the PNG
(max 1 MB) to a PRIVATE repo under images/ and queues a local
secretary item (`secretary add-local sketch ...`) with the link and
the download command. Needs in comms-app.env:
    SKETCH_REPO=OWNER/PRIVATE-REPO
(unset: Send answers 503). SECRETARY overrides the tool path.

Draw on a picture (#349): "picture" on the sketch pad (or paste an
image) puts a photo or screenshot under the ink, fitted to the pad.
The eraser removes ink only; undo and clear remove the picture too.
A sketch too big as PNG is sent as JPEG (still max 1 MB).

Pictures (#120): "Picture" next to Send picks an image (or paste
one into the box). The phone redraws it (max 2000 px, PNG, else
JPEG; under 1 MB; drops EXIF) and shows a preview. Send commits it
to SKETCH_REPO and posts ONE comment on the issue: your text plus
the image link. Same SKETCH_REPO setting as the sketch pad.

Files (#774, decision 0082): the same picker also takes a PDF or a
text file (.txt .md .log .csv .json .yaml .yml .conf), up to 1 MB. It
shows as a chip (name, size, x), uploads to SKETCH_REPO/files/ when
attached, and the issue text gets a download link. The server checks
the extension and the content (PDF starts with %PDF-; text is UTF-8,
no NUL); HTML, SVG, archives and programs are refused. Files are only
served as a download (`/api/file/`, attachment + nosniff).

Link summaries (#220, decision 0049): tap a web link in an issue or
on /chat -> Open / Summarize / Copy. Summarize posts to /api/lookup,
which runs modules/agent-firewall/summarize-url-quarantined
(LOOKUP_BIN) under SCOPE_CMD and shows its summary under the link,
labelled "from the web, unverified". One at a time, LOOKUP_DAILY_MAX
a day (default 20), logged to STATE_DIR/receptionist-lookups.jsonl
(mode 600). #1289: each summary is kept per exact URL in
STATE_DIR/link-summaries.json (mode 600, no expiry, 500 entries,
oldest dropped). Summarize shows the saved text with its date at
once, no cap use; "Summarize again" (`again:true`) reruns and
replaces it. Failures are not saved. SUMMARIZE_LINKS=0 turns it off (plain links, API 404).

Case summaries (#1728 step dl-50198f06, #3568): the case details header has a Summarize button with four ranges: all time, today, last week, since last summary. POST /api/case-summary {issue, range} (range all, today, week or last) reads the case's comments plus the commits and changed files of up to 5 linked pull requests, keeps the ones inside the range (case_summary.py; a file counts at its PR's last commit) and sends them to the same quarantined, tool-less Haiku as link summaries (modules/agent-firewall/quarantine.py). It shares their slots, daily cap and log. The time of each case's last summary is kept in STATE_DIR/case-summaries.json (mode 600). "Chat about this" under a summary opens the chat panel and sends the summary as a context block (`POST /api/chat` with `context: {case, text}`), shown as "Case #N summary (shared by the Chat about this button, not typed by you)"; the question box stays empty and the receptionist asks what you want to know about case #N (#3912; a case number sent as digit text is accepted, #3923). A summary never names an account login, @name or email: case_summary.py strips them from the model output (#3912). At phone size a long case title scrolls inside the header (capped at 30vh), so the Summarize button stays in view (#3843). SUMMARIZE_LINKS=0 hides the button (API 404).

Md reader (#252): a link in an issue to a .md file on GitHub
(github.com/OWNER/REPO/blob/REF/PATH.md) opens in a popup instead
of a new tab; "GitHub" in its title row opens the original. The
server reads the file with gh (GET /api/md/OWNER/REPO/REF/PATH.md),
only for owners of COMMS_REPO, SKETCH_REPO or APPROVE_REPOS; other
owners, dot segments and non-.md paths get 404. Minimal markdown,
built from DOM nodes (file text cannot inject HTML). Relative links
in the file open in the same popup. Not yet: branch names with "/"
(they open in GitHub), images, real tables (shown as text).

Receptionist (#80 step 2): /chat. Quick questions answered by Claude
Code with Haiku, read-only: only Read/Grep/Glob, `--restricted` (no
user settings or hooks; file tools stay in its folder), run in
RECEPTION_DIR (default ~/.local/share/claude-setup/receptionist),
refreshed per chat with a copy of the wiki (*.md) + issues.md (active
board snapshot, plus Verify/Parked and the last 20 Done cards
from `BOARD list`, cached 10 min, #96). It runs in its own memory-capped scope (SCOPE_CMD,
systemd-run 250 MB): this service's 60 MB cap would kill it. One chat
at a time (429 = busy). Follow-ups resume the session. Log (private,
mode 600): STATE_DIR/receptionist-chats.jsonl with tokens per answer.
After a reload the page shows the last 20 turns from that log
(GET /api/chat/history/SID), with the secretary updates placed
between the turns by time (`ts`, epoch seconds, #136). After CHAT_MAX_TURNS (30) turns the
next question starts a fresh session (caps token growth); "New
chat" does the same at once. "< todos" (back to the list) floats
bottom right, under the back-to-top button (#98).
On the todo list the back-to-top button sits half an inch (48 CSS px) higher, and its label and arrow are 2pt bigger than before (#266; 2pt more than the button font, which is the browser default for buttons, not the page text size).
The question box, Ask button and status line sit in one footer that stays at the bottom while you scroll (#153); "< todos" and back-to-top float just above it (the page measures the footer height). On a short chat the footer still sits at the screen bottom. Since #4525 only the conversation (`#chatlog`) scrolls, not the page, so its scroll bar ends above the footer. Test: `tests/test_chat_scroll_pinned.py`.
Minimize ("_") on the chat panel keeps a small "chat" tab on every page you open, until you close the panel with "x" (#154; kept in the phone browser).
Page lock (#4521): while any overlay is open (details sheet, settings, new issue, chat panel), the page behind it stays fixed, through one shared `lockPage(key)` / `unlockPage(key)` pair; closing one overlay over another keeps the lock, and the last close restores the scroll position. Test: `tests/test_overlay_locks_page.py`.
#N in a chat answer opens that card in the todo app, not GitHub (#146): inside the chat panel it minimizes the panel and opens the card; on /chat it goes to /?open=N. Only messages from the same origin open a card.
A gray "x" in the question box clears it; it shows only while the box holds text (#3796).
Stop (#3728): while a turn runs, an "x" at the end of the thinking line sends `POST /api/chat/cancel` (token checked). The server kills the turn's process group; nothing is logged or routed, and the page puts the question (and pictures) back in the box: "stopped: question kept".
Search (#3804): the magnifier in the chat header opens a search bar: plain-text, case-insensitive search over the chat, restored history too. Hits are highlighted, "N of M" counts them, next/previous (and Enter, Shift+Enter) wrap around, and an open search re-runs when a new message arrives. Closing the bar clears it.
Links (#3820): a link lookup that fails writes its "could not read" line to the chat log before the reply is sent, so a phone that closed the socket still finds it after a reload. Long-press on a link opens no iPhone Safari link menu (the app's Open / Summarize / Copy menu instead).
Needs Claude Code logged in for this user (CLAUDE_BIN).
Routing (#80 step 3): when a chat is about an issue or asks for
work, the receptionist ends with `ROUTE: #N why`; the app hides that line and
queues the whole session as a local secretary item (kind chat).
Nothing goes to GitHub from the receptionist: Claude checks it first.
With no open issue that fits it ends `ROUTE: new why` and writes the request itself: Title:, Details:, Priority: P0-P4 (#3880). A `ROUTE: new` answer with no Title: line gets one follow-up turn in the same session asking for the three lines; still none: it is queued anyway and the server logs one stderr line. The server then posts one separate update in the chat, "Sent as requests item 7 and item 8" (#4495, every id of the turn in order, edits and cancels too; it is not part of the answer); the receptionist says "I sent it", never "I filed" (a card number exists only once Claude files one).
A reply whose last line offers to send instead of sending ("If you want I can ...", "Want me to ...", "Tell me what you want ...") with no ROUTE line gets one follow-up turn in the same session (`route_tags.OFFER_ASK`: send it now), the same retry as a reply that promises a later send (#4240, #4550). Test: `tests/test_reception_no_offer.py`.
Route by subject (#4504): the prompt routes to the issue a request is about, not one it only mentions: a question about why a worker, the router or the board did something goes to that tool's card or `ROUTE: new`, never to a card named only as an example. Test: `tests/test_receptionist_route_subject.sh`; rules in wiki/howto/receptionist-rules.md.
recent.md lists each request routed from that chat (chat-watch.json) with its state, read-only from the secretary DB: waiting, being worked on, answered on #N, card #N filed or closed: NOTE (#3888).
When a chat is routed to #N, the app itself adds an update bubble "Passed to #N (tap to open)", also after a reload (the log keeps `routed` per turn, #152). Limit: `routed` is logged before the hand-over, so if queueing fails the bubble still shows.

Time in the app (#139): while the page is visible and was touched
(tap, key, scroll) in the last 5 min, it POSTs /api/active (token
checked) with each 20 s refresh. The server marks that minute in
STATE_DIR/app-active.json (mode 600; minutes of the day per date,
last 60 days; no content). Not in the header (user asked,
#139); /stats starts with "Today: you N min today".
gsu runs today are added from gsu's log dirs (GSU_LOG_DIR, default
/var/log/claude-sudo-window, read-only): start.stamp to audit.md
(or run.log). Then: "you 14 min today (app 9, gsu 5, 2 runs)".
Your actions today (comments, reactions, issues, chats, reviews,
sketches; not reminders) are counted from the secretary DB
(read-only, local day): "..., 12 actions".
Tap the usage line for /stats: the last 14 days as bars (app solid,
gsu faded) and a table (min, app, gsu, runs, actions). No script.
Above the table, a Flow panel (#936): cycle median/p90 for worker and
manager cards, rework %, worker time busy / no cards, for the last 7
days. The numbers come from `tools/report-card-flow --json` logic
(flow_data, one copy of the math). Cached 10 min and refreshed in a
background thread, so /stats never waits on GitHub (first load shows
"loading"). A failed refresh keeps the old numbers and retries in 1
min. Env FLOW_CARDS_FILE (a cards JSON) replaces the gh read in tests.

Private wiki copy (#69 c): /wiki/ serves static HTML from WIKI_HTML
(default ~/.local/share/claude-setup/wiki-html), built by
modules/wiki-viewer/render-wiki-as-html.py. Only files inside that
folder (no .., no symlinks out) and only html/css/js/svg/png/txt.

The copy also shows the private wiki (~/<private repo>/wiki: this
server's state and open gaps, decision 0032), under "Private".

The private wiki is re-rendered every 30 min by the clock user job
`render-private-wiki` (modules/clock/user-jobs.d, #2600).

Live-app UX snapshots (#647): the clock user job `snap-live-app` (modules/clock/user-jobs.d, #2593) runs `tools/snap-live-app` every 30 min; it snaps at 390x844 when 6 h passed (30 min while a `ux` card is in Verify), runs the checks of [wiki/ux-check-inventory.md](../../wiki/ux-check-inventory.md), opens a `ux` card per failed check and keeps the newest 20 PNGs. The browser runs in a throwaway podman container of the #187 image (`localhost/claude-browser`) with the pinned Playwright venv mounted read-only (#653); set both up once with `tools/check-comms-app-browser --setup`. Without them the tool prints `skipped: ...` and exits 3. It also skips (exit 3, no last-run stamp, so the next 30-min tick retries) when MemAvailable is below `SNAP_MIN_MB` (default 800), the same RAM admission as `tools/check-comms-app-browser` (#636, #868). The container reaches the app on the host's loopback through pasta `--map-host-loopback`. The snap URL is `http://BIND:PORT/`: `comms-app.env` first, else the BIND/PORT defaults read from `serve-comms-app.py` (the WireGuard address; `0.0.0.0` is dialled as loopback). A non-loopback address is passed to the container unchanged and routed out through pasta, so no extra map is needed (#882). Tests: `tests/test_snap_live_app.py`.

Login step (#261, off by default): set `LOGIN_SECRET_FILE` (mode 600, made by `modules/security/totp/totp-verify.py new-secret`, scanned into an Authenticator app) and every page and API call needs a session, even on the VPN. `/login` takes the 6-digit code; `/api/login` runs `totp-verify.py` (code on stdin, replay block, 5 wrong = 15 min lock) and sets a random session cookie (HttpOnly, SameSite=Strict, Secure). Only its SHA-256 is kept, in `STATE_DIR/login-sessions.json` (mode 600), so a restart keeps you logged in. Idle limit 30 days (`LOGIN_IDLE_SECS`), hard cap 90 days (`LOGIN_MAX_SECS`). Default deny: the gate sits at the top of `do_GET` and `do_POST`; only `/login` and `/api/login` are open. Fails closed: an unreadable or missing secret means no one can log in. Use a different secret from the approval secret (#249): this one must be readable by the app, so Claude could read it; it keeps out a stranger on the VPN, not Claude. `Secure` cookies need HTTPS (#183); on plain http set `LOGIN_COOKIE_SECURE=0` or the browser drops the cookie. Log out everywhere: delete `STATE_DIR/login-sessions.json` and restart. Not built yet: a log-out button, per-person secrets, the user's setup. Tests: `tests/test_comms_app_login.sh` (L1-L18).

## Pending steps (#436)

The status lines under the search bar end with a "Pending" block: the
steps `secretary pending` lists (deploy and gsu runs not done), read
read-only from the secretary DB by `/api/status` (`pending`). A step
leaves the block when it is marked done.

## Worker alarm row (#504)

Why a Now card has no worker block (#650): the router heartbeat carries `routes` (its routes table: card, worker, state, PR URL, `user` = last auto-review said needs-main-review). `issue_list` adds `y` to each Now card: "claude4: PR 414 waits for review (free for other cards)" or "(idle since HH:MM)" (route state review, worker not busy on the card; "the manager's OK" when `user`; a worker busy on the card, e.g. a rebase, shows its normal block, #1398), "claude4: waiting to start" (route running, no task line on the card yet) or "claude4: idle since HH:MM" (idle, no route). The page draws it as a `.wy` header row in the worker's color above the card; a running card gets none. An idle block whose worker has a review row ends "; #602 waits for review" (tap scrolls to the card). No GitHub call per render; a heartbeat older than 15 min is ignored. Tests: `tests/test_now_why.py` (NW1), H13b-H13c in `tests/test_route_cards_to_workers.sh`. The "every Now card has a block or a reason row" line for wiki/ux-check-inventory.md waits for #647 to reach main.

Now order (#4499): manager cards first (label `manager`, or the card's worker is the manager), a thin divider, then worker cards; each group keeps its order, and the divider shows only when both groups exist. Test: `tests/test_now_manager_band.py`.

Issue details (#4540): above the comments, the issue page shows the live status block of the busy worker whose task line names the card (`block` in `/api/issue/N`, drawn by the main page's `cblock`); no such worker, no block. A manager-repo card has no block (#4640): its number belongs to another repo. Tests: IB1-IB2 in `tests/test_serve_comms_app.sh`, M8 in `tests/test_manager_repo_cards.sh`.

Assigned worker (#3949): a Now card whose worker is assigned (STATE/ASSIGN/WORKER holds the card number, set by tools/assign-worker) gets an "assigned to #N" chip, with "until HH:MM" (America/Chicago) when STATE/ASSIGN-UNTIL/WORKER holds an end time (#3950). It replaces the P0 chip (`p0_chip`, #544) and shows with or without a P0. An ASSIGN file that is not a number is ignored.

The status area starts with one "Alarm:" row from `tools/worker-alarm show` ([plan](../../wiki/plans/worker-idle-alarm.md)): "Alarm: OK", or one bold row per alarm ("Alarm: claude2 NO CARDS: ... (12 min)"). The app adds no thresholds of its own: it runs the tool with the router's settings file (`~/.config/claude-setup/claude-wake.env`, override `WORKER_ALARM_ENV`), so ROUTE_ENABLED and the ALARM_* numbers are the router's. "router off" means ROUTE_ENABLED is not 1 there (the tool is silent then, so the app does not call that OK); "check failed" means the tool exited non-zero or timed out (20 s). The app never runs the tool inside a request (#4622): it answers from its cached copy at once, and a copy older than `WORKER_ALARM_TTL` (30 s) starts one background refresh (one run at a time; the cache is also warmed after the server starts). With no copy yet the row reads "Alarm checking" and counts as no alarm. A failed refresh keeps the old copy and retries after 15 s; only with no copy, or a copy older than 300 s, does the row show "check failed" (#4636). `/api/status` returns it as `alarm` ({state: ok, alarm, off, error or checking; lines}). Tests: WA1-WA6 in `tests/test_serve_comms_app.sh` (the real tool on a fixture heartbeat).

## JS error log (#110)

`help.js` (on every page) sends `window.onerror` and unhandled promise rejections to `POST api/client-error`: `{msg, src, line, col, stack, page, ua, time}`, at most 10 per page load, no user input. The server (`client_errors.py`) checks the types, cuts the fields (msg 300 chars, stack 2 KB), and appends one JSON line to `STATE_DIR/client-errors.jsonl` (mode 600; at 1 MB it moves to `client-errors.jsonl.1`, one rotation, so at most about 2 MB). Each client address may send 10 a minute (the 11th gets 429 and is not logged). A new error signature (msg + src + line) queues one secretary `alert` item a day (at most 5 a day in all; the dedupe state is `STATE_DIR/client-error-alerts.json`). Usage analytics are not part of this.

How to read it (on the server): `tail -n 20 $STATE_DIR/client-errors.jsonl | python3 -m json.tool --json-lines`, or `grep '"page": "/chat"' ...`. Each line has `time` (epoch seconds), `client` (VPN address), and the fields above. A phone browser that blocks scripts or has no JS sends nothing. Tests: `tests/test_client_errors.py` (unit) and `CE1-CE5` in `tests/test_serve_comms_app.sh`.

### Never reached the server vs server slow (#959)

A write that times out (90 s, `tfetch`) says "could not reach the server (check your connection)" if no `api/active` ping got through while it waited, else the old "timed out: the server is slow" text. Every failed `tfetch` is kept in localStorage (`fetchfail`, 10 at most) and sent to `api/client-error` as `kind: fetch-fail` (`url`, `start` epoch ms, `ms` waited, `online` = navigator.onLine, `ping` = 1 if a ping got through) when the next ping works; no alert is queued for it. `tools/report-client-timeouts [--hours N]` lists them by hour. New issues send a client-made `cid` with `POST api/new`; `repeat_ids.py` returns the first issue for a repeat id (in memory, 200 ids; a repeat that arrives while the first try runs waits for it), and the page retries once on its own with the same id. Tests: `tests/test_repeat_new_issue.py`, `tests/test_client_errors.py`, the "#959" case in `tests/take-screenshots.py`.

## Agents page (#1220)

`/agents` (and `/api/agents`) show one 38-column block per role agent:
state (ok / working / stuck / off / no data), last and next run (Chicago time, with the real
CST or CDT label; fixed CST when the host has no tzdata, #4672), inbox, cards filed today, last
action, blockers. Read-only. Cards filed comes from the journal key
`cards_filed` (an integer) and shows n/a when absent:
role agents must write that key (own card). Add an agent by adding one
entry to `AGENTS` in `agents_view.py`. Tests: `tests/test_agents_view.py`, `tests/test_agents_route.py` (routes).

## Deadline alerts (#1730, decision 0150)
`tools/deadline add WHEN "TEXT" [--card N]`, `done ID`, `list` keep manager deadlines in STATE_DIR. The clock user job `modules/clock/user-jobs-fast.d/deadline-tick` (every 3 min, #2582, #2596; was deadline-tick.timer) runs `deadline_push.py tick`: one Web Push when a deadline arrives, one when its task is marked done before it, one when a card enters Pending approval (decision 0180, from `tools/board cards-json`), nothing for anything else. The app badge counts those events (approvals only while the card still waits); opening the app clears it (`/api/push-seen`). The Settings button asks for permission after a tap. Needs `STATE_DIR/vapid-private.pem` (the user approves it; without it events are recorded but no push is sent), HTTPS that iOS trusts, and a firewall rule for Apple's push service if one is needed. Code: own Web Push on python3-cryptography, see decision 0151. Tests: `tests/test_deadline_push.py`, `tests/test_pending_approval_push.py`.


`/hub-status` (and `/api/hub-status`, #1842; `/api/status` is the older todo status line) show whether the hub is alive: sync lag, last tick time ("STALE" after 30 min), tasks, deadlines, workers, open cases. It reads the hub's `GET /status` over the unix socket in `HUB_SOCKET`; if the hub does not answer it shows the clock mirror (`HUB_MIRROR`) and its age. Read-only. Tests: `tests/test_status_page.py`.

## Parts

- `README.md`: this page.
- `serve-comms-app.py`: the web server.
- `status_page.py`: the hub status page (#1842).
- `notes_chain.py`: sticky-note chain for chat notes (#3733, decision 0260).
- `chat_memory.py`: shared search over live and rotated chat files (#4259). Test: `tests/test_chat_memory.py`.
- `chat_topics.py`: topic key per chat turn, newest topic first in recent.md (#4522, decision 0323). Test: `tests/test_chat_topics.sh`.
- `assign_view.py`: Assign button data: check, apply, view of assignments per card (#4322). Test: `tests/test_comms_app_assign.py`.
- `edit_cancel.py`: the receptionist's `EDIT: item-N` and `CANCEL: item-N` lines; act only on a waiting item from this chat (#4248). Test: `tests/test_edit_cancel_routed.py`.
- `activity_chain.py`: receptionist activity chain, one line per turn, file `receptionist-activity` beside the notes (#3819, decision 0264). Test: `tests/test_activity_chain.py`.
- `card_history.py`: card history view: milestone lines, people comments in full, bot notes folded (#4666). Test: `tests/test_card_history.py`.
- `page_header.py`: the one page header (home link "Claude todo", page name, theme button) for comms-app pages and the wiki viewer (#3913). Test: `tests/test_page_header.py` (also guards against hand-written `<h1>` headers).
- `agents_view.py`: the agents page.
- `case_summary.py`: picks the case items inside a Summarize time range (#3568).
- `route_quote.py`: accepts a ROUTE quote only when it is a substring of a user turn, and picks the request lines from it (#4217). Test: `modules/comms-app/tests/test_route_quote.py`.
- `route_tags.py`: reads every ROUTE line of a receptionist reply, so one reply can queue several cards (#4240); `offer_unsent` spots a last line that offers instead of sending (#4550). Tests: `tests/test_comms_app_multi_route.py`, `tests/test_reception_no_offer.py`.
- `correction_rules.py`: stores rules from corrections for the receptionist prompt (#4218). Test: `modules/comms-app/tests/test_correction_rules.py`.
- `correction-rules.md`: the rule list `correction_rules.py` reads (#4218).
- `comment_queue.py`: a comment typed while GitHub is down is kept on disk and posted once, in order, when it is back (#1656, decision 0259). Test: `tests/test_comment_queue.py`.
- `note_case_watch.py`: posts a case's answering comment to the linked sticky note once (#3960).
- `scores_view.py`: the scores page (four cards from report.json).
- `ask_rules.py`: rules for answer buttons; also `QUOTE_RULE`, the receptionist rule for a quoted question (`> [AUTHOR, TIME] text`); RECEPTION_PROMPT holds a copy and `tests/test_reply_quote_author.py` fails if they differ (#3757).
- `chat_threads.py`: comment threads.
- `client_errors.py`: phone error reports.
- `deadline_push.py`: deadline and approval Web Push.
- `gsu_review.py`: gsu plan review.
- `hub_wake.py`: wakes the hub.
- `post_chat_handoff_to_hub.py`: chat hand-off to the hub, only when the replies switch is new (#2772); otherwise `add-local`.
- `login_gate.py`: login check.
- `queue_order.py`: card order in the list.
- `repeat_ids.py`: repeated card ids.
- `session_restore.py`: session restore.
- `wiki_comments.py`: comments on wiki text.
- `relay_line.py`: one short line per case update (#4216).
- `quote_target.py`: finds the author of a quoted update or worker message and flags a reply that takes the change on itself, so the server retries once (#4524).
- `deck.js`: the phone page script.
- `pin-browser-tar.sh`: pins the browser image tar.
- `comms-app.service`: the live app unit.
- `comms-app-dev.service`: the dev app unit.
- `tests/`: tests and screenshot scripts.

## Scores screen S1 (#3239)

`/scores` shows four cards in a fixed order: safety, flow, honesty, cost ([plan](../../wiki/plans/pain-report-scores.md), C6). It reads `report.json` (env `PAIN_REPORT_JSON`, default `/run/pain-report/report.json`), written by `modules/pain/scorer/report-reader.py`, and copies the values; it never computes. A missing or bad file shows "no data" four times, never 0; the reader's `stale` status shows as "stale" on the card. Keys named total, sum, overall or score are dropped, so no total can appear. Keys starting `week_ago` or `prev` are gray. Not built yet: the red-above-limit rule (the schema has no limit field) and the S2 spot check. Code: `scores_view.py`. Tests: SCR1a-f in `tests/test_serve_comms_app.sh`; the 390 px check is in `tests/take-screenshots.py`.

Sticky notes (#3733, decision 0260): a row of small boxes at the top of the chat, one per open note (max 20% of the screen height, scrolls sideways, no space when empty). `GET /api/chat/notes` lists open notes; `POST /api/chat/notes {text, waits, sid}` adds one (token-like text refused, 400 chars max). An L4 chat answer on the note's thread closes it. Stored by `notes_chain.py` in `STATE_DIR/receptionist-notes` (0600, hash chain plus a `.head` file; a broken chain gives a 500 and the row says so). Test: `tests/test_sticky_notes.py`.

Note status (#3900): `GET /api/chat/notes` lists open and answered notes with `status` (open or answered), `answer`, `answered_at`, `case` and `follows` (the note it follows up, 0 = none). `notes_chain.link_case` links a note to its case, `notes_chain.answer` writes the answer, `notes_chain.thread` reads a follow-up chain oldest first. The chat relay (`updates()`) now sends only answers and major updates: Claude's done note, a hand-over to the planner, a reply on a watched case and a card leaving the board. It no longer sends 'is working on', 'handled it', 'noted it' or '#N is in: COLUMN'.

Archive (#3919, #3930): opening an answered note sends `POST /api/chat/notes/ack {id}` (404 unless the note is answered), which writes an op "ack" to the chain. An answered note leaves the list 48 h (`notes_chain.ARCHIVE_AFTER`) after its ack, or 48 h after the answer if it is never opened. Done notes are dropped at once. Tests: `tests/test_sticky_notes.py`.
