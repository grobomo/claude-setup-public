# Glossary
<!-- Index: Glossary: names and levels L1-L4 -->

Short meanings of names used in this wiki and the code.

## Levels (#267)

Numbered by model size, smallest first (the user on #239, 2026-12-13).

- L1 = receptionist (Haiku): quick chat answers in the comms app.
- L2 = support agent (Sonnet): triages new issues, writes `[L2] Brief:` comments, picks worker cards.
- L3 = workers (claude2 and up, default model, Opus per #239): do one card each.
- L4 = manager (claude, default model, Opus per #239): plans, reviews, merges.

- Secretary (#3988): the queue that takes your GitHub and chat messages and hands them, one item at a time, to the manager. It does not act itself. "Claude" is a product name (Claude Code, Claude Opus), never a role: the one who acts is the manager. See decision 0273.

Issue tag (#412): `tools/board add` starts the issue body with the opener, `[L3 claude4]` for a worker or `[L4]` for the manager, so case stats can count by level. It reads `CLAUDE_AGENT` or the login name; `BOARD_AS=L1` or `L2` overrides it.

Old -> new (before 2026-12-13):

- L1 (support agent) -> L2. History (plans, decisions, lessons, rca, old GitHub comments) keeps "L1"; read it as L2.
- Receptionist, workers, manager had no number.

Old ids kept on purpose (renaming them is phase 2 of [plans/level-rename.md](plans/level-rename.md)); they all mean L2: `modules/l1-support`, `triage-issue-with-l1`, `report-l1-dispatch`, env vars `L1`, `L1_DAILY_MAX`, `L1_DISPATCH`, `L1_LOG`, log `l1.log`, `l1-dispatch.txt`, plan files `l1-*.md`, the `[L1]` comment marker (still read, no longer written).

## Other names

- gsu run: the user's one-time sudo step; older pages use its old name (#227, [plans/gsu-run-rename.md](plans/gsu-run-rename.md)).
- watch group: the nodes that watch each other's beats (plan: [plans/watch-group.md](plans/watch-group.md)). Each node beats to the others and alerts when one goes quiet. Watcher nodes run checks only: they check the beats and alert, but have no work of their own.
- assign (was: pin): keeping one worker on one card on the user's word (`tools/assign-worker`, label `assign-of-N`, state dir `ASSIGN`). "pin" now means only a hash pin or the app's card pin (#3950, [ux-principles.md](ux-principles.md)).
