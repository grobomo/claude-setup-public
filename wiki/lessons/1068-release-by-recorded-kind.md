# Lesson: when a run is handed back, release the counter by the kind recorded at start, never by guessing from a count (#1068)

The router guessed "it was a rebase run" from `n == MAX_FIXES and rb`. When #1065 let n grow to 3-5, the guess broke: an extra fix run on a PR with an earlier rebase lowered rebases. The run kind (fix or rebase) is now stored in `fixes.kind` when the run starts, and the hand-back reads it. Old rows without a kind still use the old guess.

Check: tests/test_route_fix_cap.sh K1-K4 (n=3 with rb=1, both directions).
