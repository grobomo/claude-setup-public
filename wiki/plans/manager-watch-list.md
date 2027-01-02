# Plan: manager watch list (#4747, dl-b19794db)
<!-- Index: Plan: manager watch list || shared sticky notes for open problems; Stop hook blocks when a check is overdue (#4747) -->

Status: built in #4747 (part of #1728).

## Why
The user (2026-12-31 22:06:37 CST): "youll forget about tje app problem if you simply delegate and start working on the next item. id like there to be a tracking system of pending unresplved issues you are keeping an eye on". 22:07:40: the same system as the secretary sticky notes (decisions 0240, 0260), "shared across all manager agents".

## Design
- Store: one JSON file per note in `MANAGER_WATCH_DIR` (a setgid group directory both manager accounts write, mode 2770), else `STATE_DIR/manager-watch`. Local files like 0260: no GitHub calls, no label, no router input.
- Safe writes: temp file in the same directory, then `os.replace` (atomic), mode 0660. A reader never sees half a note; either account can update a note the other wrote. Two checks of one note at the same moment: the last write wins; both are valid results.
- Note: id (`w-` + sha1 of owner and quote), quote, time, owner (dl- key or #N), check command, every (min), next check, account, last result, closed, evidence.
- Close: only when the check exits 0; its output is kept with `tools/keep-output` (the evidence tools/follow-up uses, #3522). A failing check stays open and gets the next check time.
- `tools/delegate --priority user` opens a note by itself; its check is `tools/manager-watch key-done KEY` (the key has a done row).
- SESSION FACTS: the open notes show right after the header, overdue first.
- Stop hook: `watch_notes.stop_reason()` blocks while a check is overdue, after the secretary items (the user's own words stay first). Fails open.

## Not reused
tools/follow-up posts to a card on GitHub; the card asks for no GitHub calls, so only its keep-output evidence is reused.

## Research (rule 7)
Not done: no answer came back. The broker query (r/sysadmin: "how do you track open incidents you delegated so they are not forgotten") got no reply before this PR, and a direct try on 2027-01-01 with `tools/reddit search sysadmin ...` failed: the reader is not installed for this worker user (`~/projects/reddit-reader/.venv/bin/python`: No such file). The design stays open to change once a research run answers; see PR #4238.

## Needs the manager
Create the shared group directory and set `MANAGER_WATCH_DIR` for both accounts (sudo). Until then each account has its own list.
