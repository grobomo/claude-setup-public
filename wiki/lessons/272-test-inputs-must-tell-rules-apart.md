# Lesson: a test input must make the right rule and a nearby wrong rule disagree (#272)

`secretary say` now refuses a reply whose LAST non-empty line ends in `?` without an ask marker. All my first tests passed. Then I mutated the guard to look at the FIRST line instead, and every test still passed: each test text was one line (or had its `?` on the first line), so "first line" and "last line" gave the same answer. The tests proved the guard ran, not that it read the right line.

The fix was two multi-line inputs: a `?` on an early line only (must pass) and a `?` on the last line after a plain one, with trailing blank lines (must refuse). Now the first-line mutant fails a test.

Rule of thumb: for each condition (last line, non-empty, after a flag), list the closest wrong version and make sure at least one input gives a different result under it. Single-line inputs hide every "which line" bug.

Check: break the rule into its nearest wrong neighbour (first vs last, `<` vs `<=`, any vs all) and run the tests; at least one must fail.
