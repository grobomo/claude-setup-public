<!-- Index: Lesson 1850: a poster scan must cover every caller of the post path -->
# Lesson: a poster inventory must scan every caller of the post path, not one directory (#1850)
Topics: testing workers

The level-3 watchdog posted with the voice "L4 watchdog", which the claim gate (#1607) does not exempt, so 1989 escalations were refused over a day. Its tests used a fake secretary, and the poster scan only grepped tools/ for raw gh, so a module calling `secretary say` was invisible (same class as #1823). **Lesson:** (1) test the voice against the real gate_poster, not a stub; (2) scan tools/ and modules/ for raw gh posts and for `secretary say` callers, so a new unlisted poster fails CI.
