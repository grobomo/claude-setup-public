# Lesson: a wrapper that eats its own option must not stop at the first foreign one (#1849)
Topics: testing

`run-all-scenarios` first parsed `--only GLOB` only at the start and `break`ed on the first other option. `run-all-scenarios --target hub --only 'rca-*'` then handed `--only` to `run-scenario` as a scenario name and ran all 27 scenarios red in 0.5 s. The first test only used `--only` first, so it passed. Loop over all arguments, keep its own, collect the rest for the inner tool.

Also: on the default stub target `rca-0009-handoff-lost` is red by design (the stub keeps state in memory; tests/test_harness_rca_1792.sh expects it), so a plain run-all prints 1 FAIL until the target choice is settled (see PR #1849).

Check: `tests/harness/test_run_all_scenarios.sh` has the case "options pass through" with `--target` before `--only`.
