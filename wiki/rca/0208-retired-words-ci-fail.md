<!-- Index: RCA 0208: retired-word lint failed in CI with no hit shown || #4852 -->
# RCA 0208: retired-word lint failed in CI with no hit shown (#4852)

## Symptom
CI job run-local-tests failed "FAIL bash tests/test_no_retired_assign_words.sh" on 3 runs: 53107029010, 53108048703 (PR #4257, #4763) and 53108566494 (#4764). The log showed only the header line "FAIL retired worker-pin words ...": 0 of the flagged lines, so nobody could see what to fix.

## What was flagged (rerun of the lint at the failing commits)
- d168f276 (#4763): tests/test_pin_word_merge_verify.sh lines 14, 40, 49 say "pinned worker", a fixture of the pin gate's own test. Fixed on that branch (its head passes now).
- bc477d8a (#4764): tests/test_route_split_twin_again.sh:30 and tools/route-cards-to-workers:412 say "pin-of-". Fixed before #4764 merged (later runs on the branch are green).
So both were real failures in the PRs, not main.

## 5 whys
1. Why no hit in the log? tools/run-local-tests keeps only lines that start with "FAIL" (or contain "out:") from a failing suite (tools/run-local-tests, `keep = ...`).
2. Why were hits dropped? The lint printed each hit as a bare "FILE:LINE:TEXT" line.
3. Why did nothing catch it? No test checked the lint's failure output through the runner; its own tests planted a word and checked only the exit code.
4. Also: with one file to scan, grep drops the file name, so a hit read "1:TEXT".
5. Why did the system let it happen? The runner's "FAIL lines only" rule is not visible to suite authors.

## Fix
Each hit line now starts "FAIL hit: FILE:LINE:TEXT" (grep -H). tests/test_retired_words_hit_lines.sh plants a word and requires that exact line.

## System that prevents it
Enforced by: tests/test_retired_words_hit_lines.sh (fails if a hit is not a FAIL line)
Proof signal: retired-word CI failures with no hit line in the log: 0
Check: bash tests/test_retired_words_hit_lines.sh
