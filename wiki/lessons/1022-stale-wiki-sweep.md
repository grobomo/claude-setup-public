# Lesson: sweep live wiki pages, not plans, for dead paths (#1022)

Plans, decisions, RCAs and lessons are dated records: a retired tool named there is history, so leave it. Only live pages (howto, inventory, README, ux) must name things that exist.

A quick sweep: grep backticked `tools/`, `modules/`, `wiki/` paths, test each with `[ -e ]`, then check markdown links and index coverage. Most hits are noise: installed paths (`~/.local/bin/x`), private-repo files, and "retired" notes that are correct.
