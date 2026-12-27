# 0235: one login per role for parallel claude -p runs (#3385)
<!-- Index: 0235 One login per role for parallel claude -p runs || draft -->

Topics: workers
Status: draft

## Context
Parallel `claude -p` runs need logins and memory. See [research](../research/2026-12-26-one-account-many-claude-runs.md).

## Options
1. One login for all runs.
2. One login (config dir) per slot or project.
3. One login per role, a long-lived token for the pool.
4. Option 3 plus one rootless podman container per `claude -p` run (#3412).

## Choice
Option 3. Per-run `autoMemoryDirectory`; lessons shared through git.

## Community check and the container option (#3412)
The research compares slot, project
and container-per-run. The community
findings (labelled as opinion, mostly
search snippets; Reddit read:
r/ClaudeAI found no threads and
r/podman had no comment on memory
limits or egress, Stack Overflow and
Server Fault returned nothing) do not
change option 3: they all speak about
isolation, not about how many logins.
A container (option 4) adds a memory
cap, a clean config dir and a
boundary, but no per-domain egress
allowlist without a proxy, and the
token stays readable by the run if
passed in its environment. It is not
chosen now: podman is not installed
(`podman: command not found`; no sudo
for the worker) and the host has 955
MB RAM and 437 MB free disk. A bare
`claude -p` start peaked at 227 MB
RSS; the container figure is not
measured. Revisit option 4 after
podman is installed; the Reddit
summaries add nothing to wait for.

## Why
Per-slot logins add renewals and share nothing. One shared credential file risks the refresh race; a token in the environment avoids writing it. Split a config dir only if re-login failures appear. Unproven: rate-limit ceiling per login.
