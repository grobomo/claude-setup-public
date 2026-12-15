# Lesson: grep a test ID before you name a new check, and anchor any sed that edits checks by ID (#555)

I added app checks named CS15c-CS15e after CS15b, then fixed one with `sed -i 's/^check "CS15c .*/.../'`. An older check further down was also named CS15c (IDs in that file are not in order), so the sed replaced both lines: the old #463 check silently became a copy of mine, and the suite still passed. Only reading `git diff` showed it. The fix: restore the old line and give mine unused IDs (CS15p-CS15r).

A related point from the same card: the router tests expected a P0 stop in one tick. Adding a 60 s grace would have broken about 30 of them. An env override for the constant (`ROUTE_P0_GRACE_S`, set to 0 for the whole file, 60 only in the new grace tests) kept every old check valid with no edits.

It happened twice on this card: my router test helpers `gj` and `sv` already existed earlier in the file; bash just redefined them, and shellcheck (SC2218) was the only thing that noticed.

Check: before naming a new check or helper, `grep -c` its name in the test file and run shellcheck; after any `sed -i` on a test file, read `git diff` for lines you did not mean to touch.
