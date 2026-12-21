# Lesson: sudo log_subcmds breaks exec of mounted scripts inside rootless podman, so a container test that passes for the manager can fail for every worker (#1926)
Topics: workers testing security

- What happened: `tests/harness/run-scenario --container NAME` failed before any step in worker accounts, but passed in the manager account. crun said `exec container process (missing dynamic library?) /repo/...: No such file or directory`.
- Why: workers run under `sudo` with `log_subcmds` (decision 0040). On Linux sudo uses `intercept_type=trace`, a seccomp filter plus ptrace on execve (man sudoers, "intercept_type", "intercept_verify"). The filter is inherited by podman and the container, and execs of files that exist only in the container fail with ENOENT. `Seccomp_filters: 1` in /proc/self/status shows it; the manager's shell has 0.
- Evidence: in a worker shell, `/usr/bin/ls` runs in the container but a script on a bind mount does not, even under /tmp and as container root, so it is not a path permission or subuid problem.
- Rule: when a command works for one account and not another, compare the process context (`grep Seccomp /proc/self/status`, the parent chain), not only the config files. `tools/check-container-exec` now tests this and names the cause.
