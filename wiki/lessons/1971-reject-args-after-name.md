# Lesson: a CLI that reads options only before NAME must refuse what follows NAME (#1971)
Topics: testing

`run-scenario NAME --target hub` dropped `--target hub` silently and ran the stub, so a worker read a red stub run as a real failure. Parse options in a loop in any order (lesson 1849), take NAME, then exit 2 with a message if anything is left. Silent ignoring turns a typo into a wrong result.

Check: `tests/test_run_scenario_args_1971.sh`; mutation: delete the guard and the first case fails.
