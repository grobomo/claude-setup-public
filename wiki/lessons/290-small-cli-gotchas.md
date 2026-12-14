# Lesson: two small CLI traps: short SHAs and default repos (#290)

1. `gh pr merge --match-head-commit` needs the full 40-character SHA. A short one fails with "Could not coerce value ... to GitObjectID". Get it with `gh pr view N --json headRefOid -q .headRefOid`.
2. `tools/secretary say '#N'` posts to the board repo. For a PR in another repo, write `OWNER/NAME#N`. A wrong target still in the outbox (`sent_at` NULL) can be fixed before the relay runs.

Check: after any `say`, read the "queued for OWNER/NAME#N" line before moving on.
