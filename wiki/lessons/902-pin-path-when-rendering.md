# Lesson: a render that bakes in `command -v` output must pin PATH (#902)

check-unit-drift.sh (#897) re-runs two installers to render their systemd units and compares them with the installed ones. The installers write `$(command -v gh)` and `$(command -v python3)` into the unit text, so the render depends on the caller's PATH. The health service runs with `~/.local/bin:/usr/local/bin:/usr/bin:/bin` and matched; a hand run from a worker shell found `tools/gh-shim/gh` first and reported a false "differs".

Fix: run the render with the same PATH the units were installed with (`DRIFT_RENDER_PATH`, default = the health service PATH). Same idea for any "regenerate and compare" check: pin every input the generator reads from the environment (PATH, locale, HOME), or the check measures the caller, not the drift.

Check: put a different `gh` first on PATH and run `sh modules/monitoring/health-checks/tests/test_check_unit_drift.sh`; test 14 must say ok.
