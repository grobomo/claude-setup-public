# 0164: Keep the sudo trace audit; container scenarios run from the manager account (#1926)
<!-- Index: 0164 Keep sudo log_subcmds trace for workers; containers from manager || accepted -->
Topics: workers security testing

Status: accepted, 2026-12-21. Part of #1728. Keeps decision 0040 as it is.

## Context
Decision 0040 logs every command a worker runs through sudo (`log_subcmds`). On this system sudo does that with ptrace and a seccomp trap (`intercept_type` default `trace`). Rootless podman started under it inherits the trap, so a worker container cannot exec mounted scripts (#1926, lesson 1926, `tools/check-container-exec`). The manager account is not under that rule, so container scenarios pass there.

## Options
- A. Per worker `Defaults>claudeN intercept_type=dso`: sub-commands logged by LD_PRELOAD. Static binaries and programs that clear the environment escape the log. `man sudoers`: "A value of dso is incompatible with sudo's SELinux RBAC support."
- B. Per command `!intercept, !log_subcmds` for podman only (the shape the sudo.conf sample uses for debuggers): no sub-command log inside any container run.
- C. No change: container scenarios run from the manager account; in a worker account `check-container-exec` names the reason (PR 1704).

## Choice
C. Nothing in the Phase 3-5 exit tests needs a container in a worker account: the container mode of the pain scenarios is optional (`PAIN_E2E_CONTAINER=1`), and the Phase 4 worker-account check (#1933) is about `systemd-run --user --scope` and the hub socket, not podman. A and B weaken an audit the user approved, to fix a test convenience.

## Revisit when
A worker task must run a container scenario itself (for example `lease-expires --container` as a phase exit). Then pick B or A in a new record and ask the user, because it changes a sudoers rule (security boundary).

## Sources
- `man sudoers` on this server, `intercept_type` (dso, trace, default).
- PR 1704 "Needs the manager" section: https://github.com/grobomo/claude-setup-public/pull/1704
- Community (forum, not docs): the sudo.conf sample exempts ptrace tools with `!intercept, !log_subcmds`: https://forums.truenas.com/t/how-to-permit-ptrace-for-strace-gdb-etc-as-root/32126/2
- Reddit r/sysadmin "sudo log_subcmds": no relevant thread (via the quarantined summarizer).
