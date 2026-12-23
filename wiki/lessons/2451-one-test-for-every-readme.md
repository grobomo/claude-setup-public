# Lesson: one test that globs modules/*/README.md beats a copy per batch (#2451)
Topics: testing

<!-- Index: One README test for all modules (#2451) -->

Four first-steps tests (#2433, #2435, #2437) each listed a few modules by hand, so a new module README was checked by nobody. One test that loops over `modules/*/README.md` checks new READMEs at once. Renaming a heading is not always safe: network and l1-support already had "## First steps", so a rename would have made two; the old section was merged into the first.
