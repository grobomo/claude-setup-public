# 0307: Guard flags agent processes not on an allow-list
Topics: security
<!-- Index: Guard agent process allow-list || the guard flags claude processes under an unlisted account (#4413) -->

Status: accepted (#4413)

## Context
The user asked that the security guard watch for unauthorized agent processes (#1728). The plan had no process check.

## Options
1. auditd execve rules: complete and tamper-evident, but root only, noisy, and needs a gsu install.
2. systemd unit or cgroup membership: only sees units, misses a hand-started shell session.
3. A read-only `ps` listing compared with an allow-list (chosen).

## Choice
Option 3, `check-agent-processes`. Program name `claude` under an account that is a worker account in the org chart, a manager account, or has a recorded operator rule (user, host, reason, ref) is allowed. Anything else is one flag-only finding. An unreachable host is a finding too (no fail-open). Remote hosts use the same `list_procs` through ssh.

## Why
No root part, so no gsu steps. Account is what ps shows reliably and what the org chart defines. Limits: a renamed binary is missed (auditd would catch it; a later card). Research: Stack Exchange and Reddit could not be searched from here; this is from man ps and the auditd docs, not community advice. The dl-cf0c9398 sensor is not in main, so `list_procs` is the single shared path until it lands.
