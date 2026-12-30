# 0301: A user correction opens a case that needs an RCA (#4370)
<!-- Index: 0301 User correction needs an RCA || accepted, part of #1728 -->
Topics: workers board-and-github
Status: accepted

## Context
User (2026-12-30 12:16 CST): "every time i correct you or a worker i need an rca written ... and how you will build ... the system better". At least 4 corrections that day, no check forced an RCA.

## Options
1. Memory note only: already failed; the manager forgets.
2. A model judges every chat: costly, and the judged party is the manager.
3. A cheap pattern check in the direct-chat hook writes a case row; a file check closes it; the Stop hook enforces a deadline. Chosen.

## Choice
- post-direct-chat.py matches correction phrases aimed at "you", the manager or a worker and appends a row to STATE_DIR/user-corrections.jsonl (time, source, verbatim text, target, card). Not alarm-agent's corrections.jsonl.
- A case closes when a wiki/rca page (working tree, origin/main or an open-PR branch) has "Correction: TIME" and a dl- key or #N on that line or on a "Prevents:" line.
- show-session-facts.sh prints "Corrections without RCA: N (oldest M min)".
- keep-working-on-stop.py blocks Stop while a case is over 60 min old.

## Why
Deterministic, hook-enforced (hooks guide), no model in the loop. Pattern matching misses some corrections and may open a false case; a false case is closed by an RCA line, so the cost is small. Missed phrases: add to WRONG in user-corrections.py.
