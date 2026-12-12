# Plan: social secretary (#191)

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
2. A page behind the VPN: friend list sorted by "due", tap a friend, add a note (typed or dictated), see the summary and 3 topics.
3. A user timer (daily) works out who is due and which dates are close, and sends the reminder.
4. Summaries: Claude reads one friend's file only when asked or after a new note; result cached in the file.
5. An own login on the page; nobody else's data in that repo.

## Privacy
- The notes are about third parties (the user's friends). Keep them in a private repo and on this server only.
- Summaries send the notes to the Claude API. Say so on the page.
- Nothing from this app goes into the public repo (rule 8): examples use made-up friends.

## Tests
- Due list: talk every 14 days, last note 15 days ago -> due.
- Birthday in 7 days -> one reminder, not daily repeats.
- New note is committed to the repo.
- Summary call gets only that friend's file.
- Mutants: off-by-one on the due date; send all files to the summary.

## Open questions (on #191)
See the issue.

## Install / Undo
After the answers: a new user or container, a private repo, a timer. Undo: stop the timer, remove the page, archive the repo.
