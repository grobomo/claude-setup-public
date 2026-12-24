# Spike: does `claude -p` keep its login under a unit with a memory limit (#2718)
<!-- Index: Spike: claude -p in a systemd unit, login and MemoryMax, sudo plan for the root variant (#2718) -->

Part of #1728 (master plan section 16, phase 2). Question: when `claude -p` is started by systemd (not by a login shell) with `MemoryMax` and `WorkingDirectory`, does it find its login (HOME, credentials) and stay inside its limit?

Tool: `tools/spike-claude-p-in-unit [--plan] [--mem 1G] [--workdir DIR]`. It runs a transient **user** unit (`systemd-run --user`, no root), first runs the same call in the plain shell as a baseline, then reports login and peak memory. It prints the root plan below and never runs it. Test: `tests/test_spike_claude_p_in_unit.sh` (stub systemd-run and claude).

Exit codes: 0 login found; 1 the unit lost the login or the run failed; 2 no user manager; 3 not testable (the shell has no login either).

## Result: user unit (run on the worker host)

Pasted output of `tools/spike-claude-p-in-unit` (unit name shortened):

```
== baseline (plain shell) ==
Not logged in - Please run /login
RESULT: not testable: the plain shell has no working login either
== output ==
Running as unit: spike-claude-p-N.service
Not logged in - Please run /login
Finished with result: exit-code
Service runtime: 4.491s
CPU time consumed: 1.938s
Memory peak: 121.6M (swap: 0B)
== result ==
memory limit: 1G
memory peak: 121.6M
login: NOT TESTABLE (baseline shell not logged in; memory figure still valid)
```

What this shows:
- A user manager works for this user once `XDG_RUNTIME_DIR=/run/user/UID` is set (the tool does it); `MemoryMax` and `WorkingDirectory` are accepted in a user unit.
- Memory: a `claude -p` that starts and stops at the login check peaks at about 120-165 MB (two runs: 165M, 121.6M). A full answer with tools will be higher; the number is a floor, not a ceiling. Sizing `MemoryMax` needs a run on a logged-in user.
- Login: NOT proven either way. A worker session gets its login from the harness (no `~/.claude/.credentials.json`), so the plain shell is not logged in and neither is the unit. The unit behaves exactly like the shell, which is the only claim this run supports.
- To finish the login question, run the tool once as a user who did `claude /login` (an interactive step for the user). Exit 0 means a user unit keeps the login; exit 1 means it does not.

## Sudo plan: root variant (needs approval, NOT run)

Why: a system unit with `User=` is what a deployed service would use. User units need lingering; system units do not. Everything below runs as an admin and leaves no unit behind (`--collect`).

1. Check the admin may use sudo: `sudo -n true` (stop if it asks for a password; the user decides).
2. Run the system unit as the worker user:
   ```
   sudo systemd-run --wait --pipe --collect --unit=spike-claude-p-root \
     -p User=USER -p MemoryMax=1G -p WorkingDirectory=/home/USER \
     /usr/bin/claude -p 'Reply with the single word OK.'
   ```
3. Expected: `OK` and a `Memory peak:` line. `User=` sets HOME, so the login should be found like in a shell.
4. If "Not logged in": retry with `-p Environment=HOME=/home/USER`; if it still fails, the login lives in the environment and not in a file, and the unit needs an `EnvironmentFile=`.
5. Limit test: repeat with `-p MemoryMax=64M`. Expected: the run is killed (`oom-kill` in the result), proving the limit applies.
6. Cleanup if a unit is left: `sudo systemctl reset-failed spike-claude-p-root`.

`tools/spike-claude-p-in-unit --plan` prints step 2 with the real user and paths filled in.
