# Lesson: a red that a test wants on purpose is not a red; let the case name the setup it is meant for (#1968)
Topics: testing

`rca-0009-handoff-lost` failed in `run-all-scenarios` but passed with `--target hub`, and `tests/test_harness_rca_1792.sh` expected the stub fail on purpose. The runner used one default for all scenarios, so a fail that was meant to happen showed up as red in the Phase 6 X4 report.

- Before calling a red a bug, run it again on each target, and grep the tests for the same case with an expected exit code.
- When one case needs a different setup, put that in the case's own data (`setup.json` `"target"`), and keep the explicit flag and env var in charge. A global default can then stay the same.
