# RCA: a card was relabelled and no log said who or why (#4668)
<!-- Index: RCA: card label change unlogged || fixed in #4668, part of #1728 -->

Found: 2026-12-31, planner draft dl-88a84e36. Part of #1728.

## Symptom
Card #4219 was filed with the labels by-claude and manager. About 10 minutes later our own GitHub account removed manager and added worker-ok and bug. No log names #4219. A search of tools/ and modules/ found no code that adds the bug label, so most likely a Claude run used gh by hand.

## Cause chain (5 whys)
1. Why was the card moved off the manager? A label edit sent it to workers.
2. Why can nobody say which run did it? GitHub shows only the account, and every run shares it.
3. Why no local record? Label edits are made with plain `gh issue edit` in about 14 files; none writes a log line. Only route-act adopt and relabel wrote to the P0 log.
4. Why could a run do it by hand? Nothing checks that a label edit goes through a logging path.
5. Why did nothing catch it? No test watches for new direct label edits, so each new tool adds one more silent path.

## Fix (#4668)
- tools/log-card-label-change appends one JSON line per change (time, card, added or removed label, who, why) to STATE_DIR/card-label-changes.jsonl.
- route-act relabel, the sanctioned way to move a manager card to workers, now logs both edits.
- tests/test_card_label_changes_logged.sh scans tracked files in tools/ and modules/ for label-edit lines. A file must call the logger or be in the known list with its line count; a new direct edit fails the test.

## Still open
The 14 known files do not log yet; each can call the logger and leave the list in a follow-up card. A run that types gh by hand is still not caught; that needs a PreToolUse hook on Bash (follow-up).
