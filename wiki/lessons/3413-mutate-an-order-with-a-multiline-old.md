# Lesson: to prove a test catches a reordering, give tools/run-mutation a multi-line OLD that swaps the two blocks (#3413)
Topics: testing

A one-line mutant cannot "move step A back after step B". Pass OLD as the line plus the block after it, and NEW as the block plus the line (shell `$(grep ...)` and `$(sed -n '/start/,/end/p' ...)` into variables). The block must be contiguous with the line, comments included; a gap prints NOT CAUGHT because OLD is not found as one string. The order itself is tested by having each fake append its name to one call log and comparing the whole log.
