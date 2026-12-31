# Lesson: keep one file per RCA in modules/pain/rcas.d, so RCA PRs never touch the same lines (#4480)
Topics: testing wiki-and-docs

<!-- Index: One file per RCA in rcas.d || #4480, RCA 0056 -->

Three maps (catalog `rcas`, rca-signals.json, OWNERS) each got one new line per RCA, next to the other RCAs' lines, so every RCA PR conflicted with the last one. Now `modules/pain/rcas.d/NNNN.json` holds the catalog row, signal, expected case and owner; `modules/pain/rcas_loader.py` merges them.

**Lesson:** a list that every PR appends to is a conflict magnet: give each entry its own file and merge in a loader. When you move data, prove it with a test that compares the merged result to the old files at the base commit, and keep a re-runnable split script (`tools/split-pain-rcas`) for PRs rebased across the move.

**Gotcha:** a mutation run uses a temp copy with no git, so a test that reads the base commit skips there; run it with GIT_DIR set.
