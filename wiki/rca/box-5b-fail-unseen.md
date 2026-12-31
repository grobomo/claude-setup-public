# RCA: a failed 5b box left no output in three box tests (#4491)
<!-- Index: RCA: box tests hid the 5b output || fixed in #4491, part of #1728 -->

Found: 2026-12-31, planner draft dl-a6133005. Part of #1728.

## Symptom
In CI the three set-up-guide box tests print only "FAIL 5b box" and nothing else (tests/test_set_up_new_vps_dry_run_all.sh, tests/test_quickstart_step10_leftovers.sh, tests/test_set_up_new_vps_real_run.sh).

## 5 whys
1. Why no cause? The 5b box ran with `>/dev/null 2>&1`; its output was thrown away.
2. Why? The 5b box was thought to be plain setup that always works; only later boxes (5c, 5d) print their output.
3. Why not caught? The tests only checked that FAIL appears on a failure, not that the failure is explainable.

Not provable here: why 5b fails on CI. A worker cannot read the CI log. Step 1 (this change) prints the last 40 lines, so the next failed run shows the cause. Step 3 (the fix) waits for that log and is a separate card.

## Options
Reddit: not asked (internal tests). A: print the output on FAIL (chosen, first). B: keep quiet and rerun by hand (no). The fix of the image prep follows once the output is seen.

## Fix
- Each test keeps the 5b output and prints its last 40 lines after "FAIL 5b box".
- tests/test_box_tests_show_5b_output.sh: fake podman whose 5b box prints a marker and exits 1; all three tests must show it. The mutant that cuts the printed output (tail -0) fails it.
