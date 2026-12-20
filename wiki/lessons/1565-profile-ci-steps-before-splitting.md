# Lesson: read per-step times before tuning a slow CI job (#1565)
Topics: testing

A job named "shellcheck" took 225 s, but the shellcheck steps took about 4 s. Six comms-app tests that someone had added to the same job took about 180 s. The name pointed at the wrong cause. A "continuous-work-tools" job (218 s) was one long serial list of test steps, 67 s of it one test.

The fix in both cases was to move steps into sibling jobs (one test in one job only), not to speed up the tools. A PR-only job (run-local-tests) ran its suites one after another; `RUN_LOCAL_TESTS_JOBS=4` runs 4 at once on the 4-vCPU runner (default stays 1 on the shared dev host, #622).

Check: `gh run view RUN --json jobs --jq '.jobs[]|{name,steps:[.steps[]|{n:.name,s:((.completedAt|fromdate)-(.startedAt|fromdate))}|select(.s>=4)]}'` lists the steps that matter. See wiki/howto/read-ci-timing.md.
