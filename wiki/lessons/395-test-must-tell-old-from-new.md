# Lesson: an end-to-end test must give the old code a way to be wrong (#395)

Card #395 made Now take only the first `#N` of each task line. The first idea for the board test was two Claudes with lines "#90 #91 ..." and "#91 #90 ...": "exactly 2 Now cards". But the old code also gives exactly 2 there (the same two cards, both listed twice). The test would pass before and after the fix, so it proves nothing. Adding a third card that only appears second in a line ("#90 #2 #91 work") gives the old code a way to show 3 cards; the mutation (old regex back in) then failed test 34m.

Check: before trusting a new test, run it against the old code (or a mutation). It must fail there.
