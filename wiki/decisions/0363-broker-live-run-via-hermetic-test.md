# Decision 0363: a live broker run in a card means a hermetic test plus a Live check
<!-- Index: Decision 0363: live broker run = hermetic test + Live check || #5281, RCA 0263 -->
Topics: workers

Status: accepted (2027-01-02, #5281)

## Context
RCA 0263: a card asked a worker for a live run of the quarantined Reddit reader on its branch. No worker can: the broker (decision 0071) runs main's code only.

## Options
1. The router broker runs a PR head's script on request (pinned head sha). Keeps a live proof before merge, but runs untrusted branch code in the quarantine, a security-boundary change that needs the user.
2. Card specs and the reviewer accept a hermetic test that pins the changed line, plus a `## Live check:` line that deploy-main runs after the merge (#1139); a failure there adds the manager label.

## Choice
Option 2. tools/file-delegate-cards puts the note of tools/broker_done_when.py on top of a card whose text asks for a live broker run.

## Why
No boundary change, reuses the existing after-merge check, and it is a card-time check (enforced, not a memory note). The cost: the live proof comes after the merge, not before; the Live check failure path covers that.

Reddit: asked via broker.
