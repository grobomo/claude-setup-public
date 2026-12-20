# Read CI timing and keep the critical path short (#1565)
<!-- Index: Read CI timing and keep the critical path short || per-step times, job split (#1565) -->

The merge line moves one PR per CI cycle (#1420), so the cycle is the slowest required job. Target: under 120 s on a PR.

## Measure
1. Pick a recent run: `gh run list --workflow test-modules.yml --branch main -L 3`.
2. Per-step seconds, steps of 4 s or more:
   `gh run view RUN --json jobs --jq '.jobs[]|{name,steps:[.steps[]|{n:.name,s:((.completedAt|fromdate)-(.startedAt|fromdate))}|select(.s>=4)]}'`
3. Whole-job seconds: `.jobs[]|[.name,((.completedAt|fromdate)-(.startedAt|fromdate))]`.
4. Look at the steps, not the job name (#1565: "shellcheck" was 180 s of comms-app tests).

## Cut
- Move slow test steps into a sibling job with the same `if:` gate (pattern: continuous-work, continuous-work-routing, #1380). Each test must be named in exactly one job: `bash tests/test_ci_runs_module_tests.sh`.
- Aim for about 80-100 s of test time per job; checkout and setup add 10-20 s.
- Job names are the keys of tools/select-ci-jobs: a new job needs no list, its paths are read from its own steps. Check: `echo FILE | python3 tools/select-ci-jobs .github/workflows/test-modules.yml`.
- local-tests.yml runs the suites for the changed files: `RUN_LOCAL_TESTS_JOBS=4` runs 4 at once (default 1).
- A new job name is a new check name: if branch protection lists required checks by name, add the new names.

## Numbers (#1565, runs on main, seconds)
| job | before | after (est.) |
|---|---|---|
| shellcheck | 225 | about 45 |
| comms-app-tests-a/b | - | about 100 |
| continuous-work-tools | 218 | about 80 x3 |
| run-local-tests | 98-244 | about 40-90 |
