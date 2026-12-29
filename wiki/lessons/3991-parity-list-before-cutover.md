# Lesson: before replacing a system, write its feature list with a gap column and a test that fails on a missing file (#3991)
Topics: workers wiki-and-docs testing

- A rewrite plan listed phases but not what the old router does, so nobody could say what the new dispatcher lacked. A page with one row per behavior (source, why, replacement or `gap NAME`) answers it.
- Make the list checkable: the test fails when a source file has no line on the page, so new router code cannot slip past the parity list.
- Gotcha: `grep -F "tools/route-start"` also matches `tools/route-start-park`. Match whole bullet lines (`grep -x`), or a missing file hides behind its longer-named neighbour.
- Gotcha: a worker token cannot read the private board, so it cannot file cards; name each gap on the page and hand the card text to the manager.
