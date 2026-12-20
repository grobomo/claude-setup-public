# Plan: social secretary (#191)
<!-- Index: Social secretary (#191) || accepted; parts 1-4 (core logic, phone page, timer, summary call API) built, see modules/social-secretary -->

Status: building: parts 1-4 done (friends.py; phone page + login; daily timer; summary call API); a page button is left. Audited 2026-12-16.

Ask (user, #191): an app for a family member to log talks with friends. A chat bot reviews the notes, summarizes them, and suggests topics. Reminders fire per friend (how often to talk), and ahead of birthdays and other dates. Access over the VPN in a web browser; maybe a private repo for the notes.

## Facts (checked 2026-12-11)
- This kind of app is called a "personal CRM".
- Monica: open source, self-hosted, AGPL-3.0, about 26k stars, pushed 2026-12-11 (`gh api repos/monicahq/monica`). Has contacts, notes, activities, birthdays and reminders. Has a REST API. No chat bot. Source: https://monicahq.com/, https://itsfoss.com/monica
- Freundebuch: a newer self-hosted personal CRM by a former Monica user; 4 stars, active (https://github.com/datenknoten/freundebuch). Too small to rely on yet.
- Hosted, paid: Clay, Dex, UpHabit, Covve, Garden ("reminds you to reach out"). They hold the notes on their servers. Source: https://alternativeto.net/software/monica
- Reddit (quarantined summaries, r/selfhosted; community opinion, weak): nothing on personal CRMs in the results; one post on lastGLANCE "People" (a recency tracker).

## Options
1. Monica in a rootless Podman container, plus a small script that reads notes through its API and asks Claude for summaries and topics.
   - Pro: reminders, birthdays, contact pages are done and tested.
   - Con: a PHP app plus a database to run, update and vet; more screens than needed.
2. Our own small page in the comms app style: a notes file per friend in a private repo, one timer for reminders, Claude for summaries.
   - Pro: tiny, phone-first, same tools we already run; notes are plain text with history.
   - Con: we build and test reminders and dates ourselves.

Leaning: 2, if the needs stay small (log, remind, summarize). 1 if a full contact book is wanted.

## Design (option 2)
1. Private repo, one Markdown file per friend: header (talk every N days, birthday, dates), then dated notes.
2. A page behind the VPN, phone-first: "Today" at the top (who is due, dates in the next 14 days), then search and the full list (over 50 friends). Tap a friend: add a note, see the summary and 3 topics.
3. Notes: one text box; typing or the phone keyboard's mic (dictation) both work, nothing extra to build.
4. Reminders show on the page only (no email, no push). A daily user timer works out who is due and which dates are close and writes the "Today" list.
5. Summaries: Claude reads one friend's file only when asked or after a new note; result cached in the file.
6. An own login on the page; nobody else's data in that repo.

## Privacy
- The notes are about third parties (the user's friends). Keep them in a private repo and on this server only.
- Summaries send the notes to the Claude API. Say so on the page.
- Nothing from this app goes into the public repo (rule 8): examples use made-up friends.

## Tests
- Due list: talk every 14 days, last note 15 days ago -> due.
- Birthday in 7 days -> on "Today" until the day, then gone.
- Search "ann" finds 1 of 60 fake friends.
- New note is committed to the repo.
- Summary call gets only that friend's file.
- Mutants: off-by-one on the due date; send all files to the summary.

## Answers (#191, 2026-12-11)
1. Option 2, our own small page.
2. Reminders: on the page only.
3. Summaries through the Claude API: OK (user's account pays).
4. Notes: typed and dictated.
5. Over 50 friends: search plus the "Today" list.

## Phases (each one worker-ok card, in this order)

1. Core logic: `modules/social-secretary/friends.py` + tests (built: #176).
2. Phone page and login: a small page over friends.py (Today list, search, add note, typed or dictated) behind the login gate pattern of the todo app. Tests: no login = 401 on every route; Today list; search over 50 friends. (built: #1125)
3. Daily timer: unit files and a script that builds the Today list and posts it on the page only (no push messages, answer 2). Tests on the script and a lint of the unit files. (built: #1253)
4. Claude summary call: one `claude -p --model haiku --tools ""` call per friend from the one-file summary input, cached, with a daily budget (the Updates feed pattern, #233). Tests: cache hit makes no call; budget stop. (built: #1270)

Not in this list (the user or a gsu window): creating the new user or container, the private repo, installing the timer, adding the test to the CI workflow file.

## Build status
- Part 1 done: `modules/social-secretary/friends.py` + tests (file format, due list, dates, search, add note + commit, one-file summary input).
- CI: the test runs locally via tools/local-tests.conf. Adding it to .github/workflows/test-modules.yml (path + one run step) needs the workflow token scope; a human does that.
- Part 2 done (#1125): `serve-social-secretary.py` + `tests/test_serve.py`; the login gate cannot be off here, and `login_gate.py` got a `cookie_name` option so the two apps on one host keep separate cookies.
- Part 3 done (#1253): `build-today-list.py` writes `STATE_DIR/today.json`; the page shows it when it is for today, else works the list out live. Units `social-secretary-today.{service,timer}` (not installed).
- Part 4 done (#1270): `summarize.py` + `POST /api/summary`, cache by file hash, daily budget. Left: a button on the page.

## Open questions
None yet; new ones go on #191.

## Install / Undo
After the answers: a new user or container, a private repo, a timer. Undo: stop the timer, remove the page, archive the repo.
