# Glossary

Short meanings of names used in this wiki and the code.

## Levels (#267)

Numbered by model size, smallest first (the user on #239, 2026-12-13).

- L1 = receptionist (Haiku): quick chat answers in the comms app.
- L2 = support agent (Sonnet): triages new issues, writes `[L2] Brief:` comments, picks worker cards.
- L3 = workers (claude2 and up, default model, Opus per #239): do one card each.
- L4 = manager (claude, default model, Opus per #239): plans, reviews, merges.

Old -> new (before 2026-12-13):

- L1 (support agent) -> L2. History (plans, decisions, lessons, rca, old GitHub comments) keeps "L1"; read it as L2.
- Receptionist, workers, manager had no number.

Old ids kept on purpose (renaming them is phase 2 of [plans/level-rename.md](plans/level-rename.md)); they all mean L2: `modules/l1-support`, `triage-issue-with-l1`, `report-l1-dispatch`, env vars `L1`, `L1_DAILY_MAX`, `L1_DISPATCH`, `L1_LOG`, log `l1.log`, `l1-dispatch.txt`, plan files `l1-*.md`, the `[L1]` comment marker (still read, no longer written).

## Other names

- gsu run: the user's one-time sudo step; older pages use its old name (#227, [plans/gsu-run-rename.md](plans/gsu-run-rename.md)).
