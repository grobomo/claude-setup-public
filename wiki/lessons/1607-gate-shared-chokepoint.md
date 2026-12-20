# Lesson: gate the shared chokepoint, and test that every poster is listed (#1607)
Topics: workers testing

Ten tools post to GitHub, but most do it through `secretary say` or `done`. One gate call in those two covers them; the rest are listed in tests/claim-gate-posters.txt as gated or exempt with a reason. A test greps tools/ for post calls, so a new poster that is not in the list fails the build instead of slipping past the gate.

Fixed machine text (a "merged by hand" line) states a result with no human to cite. Exempt it by name, and log each exempt use, instead of loosening the trigger words.

Check: `bash tests/test_claim_gate.sh`; add a fake poster call under tools/ and see "no unlisted poster" fail.
