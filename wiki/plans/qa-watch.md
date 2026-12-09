# Plan: QA watch before Done (#83)

Status: built 2026-12-09 CST (test_board 50/50, test_work_hooks
72/72, break-tested; Verify option added, card statuses kept).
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

## Undo
Delete the Verify option (cards fall back to no status; move them to
Done), remove qa-watch.tsv and the facts line.
