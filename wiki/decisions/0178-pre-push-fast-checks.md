# 0178: Pre-push runs the fast checks and local-only suites
<!-- Index: 0178: pre-push fast checks, CI runs the map || accepted -->
Topics: testing workers ci


Status: accepted. Supersedes only the "run every mapped suite" part of 0102; 0102's orphan-test and shellcheck checks stay in the hook.

## Context
#2228 (part of #1728): for an 8-file branch the hook ran 89 suites one at a time at nice 10 behind a shared lock (median sum about 21 min). Card #2076 failed 3 runs this way: pushes hit the 600 s tool limit and the runs ended with exit 137. CI's local-tests job runs the same `tools/run-local-tests` 4 jobs wide (about 3 min for PR 1920), and the merge sweep refuses a PR with any bad check, so CI already gates every merge.

## Options
a. A pass cache keyed on the tree hash: still pays 21 min once per tree.
b. A longer run limit: the shared host stays loaded and the run still waits.
c. More parallel jobs on the shared host: loads the 2-CPU host other workers use.
d. `tools/run-local-tests --pre-push`: static checks (shellcheck of changed shell files, tests/test_no_orphan_tests.sh, tools/check-test-tool-copies) plus the suites tagged `# local-only` in the map; the rest is left to CI.

## Choice
d. CI runs the same map 4x faster and gates the merge. Only local-only suites take the lock. The lock wait and the ban on --no-verify (#2007) stay. Plain `tools/run-local-tests` is unchanged.

Tagged local-only (they need this host): the real-podman tests (test_click_real_container, test_manage_firewall_container, test_verify_backup_restore) and test_lock (user systemd bus checks).

Community opinion (blog posts, not official docs): run a fast subset in pre-push and leave the full suite to CI, e.g. https://dev.to/jameson/pre-push-hooks-42g5
