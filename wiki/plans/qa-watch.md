# Plan: QA watch before Done (#83)
<!-- Index: QA watch before Done (#83) || Verify column, 48 h watch (#167) -->

Status: done 2026-12-11 (built 2026-12-09, tests passed; watch now 48 h, #167).
Card: claude-comms#83.

## Ask (user, #83)
"Whenever we build a new feature, we need a qa process which
involves monitoring for a while until behavior is confirmed to match
expectations".
Proposal on #83 (Verify column, 24 h watch); the user set the project
label and did not answer the watch time, so 24 h is the default
(one setting, `QA_HOURS`).

## Design
| When | What |
|---|---|
| feature shipped, CI green | `board verify N` -> card to Verify, due = now + 24 h |
| during the watch | user comments, app log errors, CI screenshots |
| every 12 h of the watch | short status note on the card (see below) |
| due, all good | card -> Done with a proof note (what I checked) |
| problem found | card -> Next, the problem written on the issue |

- Verify = a new Status option on the GitHub board (one click to undo).
- Due times live in `~/.local/state/claude-setup/qa-watch.tsv`
  (issue, due, note); no GitHub calls to read them.
- The session facts (start of every session) list watches that are
  due, so none is forgotten. No new timer.
- A user comment on a Verify card: `board answered` moves it to Next
  (same as today), so a complaint is never lost.

## Steps (tests first)
1. tests/test_board.sh: verify sets status + due row; `qa-due` lists
   only due rows; done/next removes the row. Break tests.
2. Show due watches in show-session-facts.sh (test).
3. Add the Verify option to the board (gh), move the cards shipped
   today, reply on #83.

## Status notes (user, #83, 2026-12-09)
Ask: "make it part of normal process to create status updates every
so often during verify period".
- `board qa-due` also lists cards due a note: every `QA_NOTE_HOURS`
  (12) since the watch began or the last note. With 24 h that is
  one note halfway, then the final proof note.
- I write it to a file (what I checked, anything odd) and run
  `board qa-note N -F FILE`: it posts the note, and only if that
  worked restarts the interval (#491).
- Note times: `qa-watch.tsv.notes`; removed when the card leaves
  Verify. Tests: test_board 39c-39g (break-tested).
- Why 12 h, not more often: 8 cards x 3 notes a day would bury
  the user's notifications; one mid-watch note per card is enough
  to show it is watched.

## Undo
Delete the Verify option (cards fall back to no status; move them to
Done), remove qa-watch.tsv and the facts line.

## Update (#167, 2026-12-11)

The watch is now 48 h (`QA_HOURS`), with a status note every 24 h. Claude no longer closes a due card: `board qa-close` (run by run-secretary.sh after each collect) closes a card still in Verify with the comment "closed due to no response after 48 hours". If the user's comment came last, the card goes to Queued instead. `board move N Done` refuses an open issue unless `--user-asked`. Plan: [verify-before-close.md](verify-before-close.md).

## Update (#1076, 2026-12-17)

The 24 h status notes are now written by `tools/write-qa-notes`, run by run-secretary.sh at most once an hour. For each card due a note it checks, since the last note: comments that are not ours, newer cards whose body says "(from #N)" or "part of #N" (one `gh issue list` call for all cards), and the service the card names (else comms-app.service). All clean: it posts the standard note with `board qa-note` (CST time, what was checked). Anything found: no note, one secretary alert listing the findings (each finding alerted once); the manager looks and writes that note by hand. Tests: tests/test_write_qa_notes.py.
