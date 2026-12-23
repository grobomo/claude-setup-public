# Run a task through the runner and prove the Phase 4 exits
<!-- Index: Run a task through the runner || the five Phase 4 exit scenarios on the real hub, and the worker-account live check (#1919) -->

Nothing here installs or retires anything. The runner is not wired into live settings (Phase 5).

## 1. Run the five exit scenarios on the real hub

Each line is one complete command (run from the repo root):

1. `tests/harness/run-scenario --target hub runner-three-runs`
2. `tests/harness/run-scenario --target hub runner-kill-9`
3. `tests/harness/run-scenario --target hub hooks-shadow`
4. `tests/harness/run-scenario --target hub manual-session`
5. `tests/harness/run-scenario --target hub banner-bell`

Exit 0 is a pass, 77 a skip (no hub on the checkout), 1 a fail. Drop `--target hub` to use the stub. The scenarios are the same files for both targets.

manual-session run 2 kills the real hub (SIGKILL) and reads the brief from a mirror file. The scenario writes that file itself, in the format of `modules/clock/mirror.py`. Writing it with the real clock code is not yet proven (see the PR).

## 2. Live check for one worker account (not provable in the harness)

Run as the manager, one line each, with a worker such as claude2 and step id `1919-live`:

- Environment: `tools/as-worker claude2 1919-live env` must show the env passed as arguments. sudo strips `CLAUDE_ROLE`, `RUN_ID`, `HUB_SOCKET`, `RUN_DIR`, so pass them as `env VAR=... cmd`.
- Scope: `tools/as-worker claude2 1919-live systemd-run --user --scope true` must exit 0. If it fails, the account has no user manager (needs linger); fallback is `ulimit -v` plus `timeout`.
- Permissions: the hub socket and RUN_DIR must be read and writable by both accounts: check with `ls -ld` on each, and `tools/as-worker claude2 1919-live test -w PATH`.

Any host change this needs (linger, directory mode) is a manager step with a row in the private server changelog.

## 3. Run a slot as its worker account (#2270)

`run-task ... --account claude2` starts `claude -p` through `tools/as-worker` as that account. sudo strips the env, so `CLAUDE_ROLE`, `TASK_ID`, `RUN_ID` and `RUN_DIR` go as `env K=V` arguments. The worker run gets no hub socket: `run-task`, on the manager account, makes every hub call. The user bus does not work for worker accounts, so the limit is `prlimit --as=` (the role's `memory_max` as address space) plus `timeout`, not `systemd-run`. `RUN_DIR` must be readable and writable by the worker (see section 2). Test: `bash tests/runner/test_run_task_as_worker.sh`.
