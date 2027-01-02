# RCA: the manager never saw its watch list (#4988)
<!-- Index: RCA: the manager never saw its watch list || session facts cut it off, notes opened silently and never checked themselves (#4988, part of #4747) -->

Found: delegate dl-d5a52632 (the user asked in direct chat whether the manager used the sticky note system; it had not noticed it). Part of #4747.

## Symptom
63 open notes, all failing checks. One note was 11 min overdue and unseen. A delegate whose card merged (#4946) kept 2 open notes. Three keys had duplicate notes.

## Timeline
- #4747 built the list, the Stop-hook block and a line in SESSION FACTS.
- The user asked on 2027-01-01 whether the manager tracked items in it. It had not seen the list.

## Cause chain (5 whys)
1. Why unseen? SESSION FACTS is about 10 KB and the harness shows a 2 KB preview. The open-ask line (up to 1.5 KB) filled it, so the WATCH LIST (line 8) was cut off.
2. Why was the list so far down? It was placed after the resume block, whose open ask has no size cap.
3. Why did a long turn not show it? Checks ran only in the Stop hook; a long turn never stops, and no timer ran them.
4. Why did notes stay open after the work finished? The default check was "key done", and nothing wrote a done row when a card merged.
5. Why did no memory or rule point at the tool? tools/delegate opened notes silently, so nothing told the manager a note existed.

## Why tests missed it
The tests checked that the list was printed, not where: a 10 KB output with the list at line 8 passed.

## Why nobody noticed sooner (missing alarm?)
No one looked at the list; the alarm that was meant to show it was the list. An overdue note had no second channel.

## Fix
- show-session-facts.sh: the watch list (due first, 8 lines, 140 chars each) comes right after the mode line; the open ask shows 300 chars plus the handoff file path.
- watch-midturn.py (PostToolUse, manager only): "WATCH: N due: ID OWNER QUOTE(60)", at most once per 10 min.
- claude-merge-sweep.service (ExecStartPost, every 2 min; no new timer, the keep cap is full): `manager-watch check --due` closes duplicates and notes whose key is done, then runs overdue checks.
- tools/delegate prints "watch w-ID opened, next check HH:MM"; drafts get a note too.
- watch_notes.add: one open note per owner and check. A merged card already wrote the done row (key-done); the sweep now applies it to every note.
- manager-watch key-started: the router's "start" row for the key's card; each note shows its stage (no card yet, card not started, started).

## Prevention
Tests assert the order and size of the first 1.5 KB, the rate limit, dedupe, auto-close and the stage. Mutants (no rate limit, no dedupe, cap of 20 lines) fail them.

## System that prevents it
Enforced by: tests/test_watch_list_unseen.sh (the watch list must sit inside the first 1.5 KB of session facts)
Proof signal: open watch notes with a passing check after one sweep run: 0
Check: bash tests/test_watch_list_unseen.sh
