# Lesson: test the suspected cause before fixing it; a fixture that matches the real data shape can disprove it (#1626)
Topics: testing router

Card #1626 suspected that route-prs read only the newest manager comment, so a plain summary posted 1 s after a send-back hid the `<!-- manager: changes -->` marker. The code (`ask_reads` in tools/route-prs) filters every comment and review with `asks()` before picking the newest, so the suspicion was wrong. A regression test (L1 in tests/test_route_prs_rest_reads.sh) now locks that in, and a mutant that reads only the newest comment fails it.

Gotcha: the first fixture put the marker on the same line as other text and the test failed against the real code. The marker counts only on its own line (MARKER_LINE, #746), as in the real comment. Copy the real comment's shape into the fixture, or a red test sends you to fix a bug that is not there.
