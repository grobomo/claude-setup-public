# Plan: one "Queued" column (#141)

Status: live 2026-12-11 (QA watch). Decision: [0041](../decisions/0041-queued-column.md).

## Goal

The user asked (#141, 2026-12-10) to merge
Inbox, Next and Backlog into one column,
named "Queued". New issues land there;
Claude orders it by priority.

## Columns after the change

- Now: what Claude works on.
- Queued: everything to do, P0 first
  (issue field "Priority", else P0-P4
  label, else P3).
- Waiting on user: an open question.
- Verify: 24 h QA watch.
- Parked: paused until a date/decision.
- Done.

## Steps

1. Backup: save every card's status to
   a private JSON file (restore path).
2. Code (work copy, then ship):
   - tools/board: "Queued" status;
     Inbox, Next, Backlog and no status
     are aliases for it; `answered` and
     `focus` move cards to Queued;
     `news` reports new no-status cards.
   - comms-app: one Queued group,
     sorted by priority.
   - Stop hook: "Queued" in place of
     "Next"; session facts list Queued.
   - Tests for each, with mutants.
3. GitHub field: rename option "Next"
   to "Queued", keeping its ID, so its
   cards move with no per-card write.
   Every other option ID is kept too
   (the API: the ID "preserv[es] the
   option's identity"; checked by
   introspection of
   ProjectV2SingleSelectFieldOptionInput).
   Changed from "add Queued, then move
   cards": fewer writes, nothing to
   undo per card.
4. Set the no-status cards to Queued.
   Check counts vs the backup.
5. Remove option Inbox (no cards).
   Check again.

## Test

- Card counts per status before/after:
  sum unchanged; Inbox/Next zero.
- `board list Queued`, app screenshot.

## Rollback

Re-add the options, restore each card's
status from the backup file.
