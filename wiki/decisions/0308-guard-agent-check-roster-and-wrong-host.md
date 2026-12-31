# 0308: Agent process check asks every roster host and flags a worker on the wrong host
Topics: security
<!-- Index: Agent process check: roster default, wrong host || supersedes part of 0307 (#4421) -->

Status: accepted (#4421). Supersedes the host scope and the "not searched" research note of 0307.

## Context
The review of #3965 (card #4421) found: the check asked remote hosts only with `--hosts`, nothing passed that flag, it matched only a program named `claude` at the start of the command, and a worker account on the wrong host passed. 0307 also said the Rule 7 search was not done.

## Options
1. Keep `--hosts` and add it to the caller: nothing calls the check yet, so the flag would stay unused.
2. Make the roster the default, with `--local` to opt out: every run covers every host, as #4413 asked.
3. Replace the check with fapolicyd or an eBPF agent (see research): enforcement, root install, a gsu card; out of scope for a flag-only check.

## Choice
Option 2. An agent process is a command word before the first option whose name is in `agent_programs` (rules file, default `claude`), so `timeout 9 claude` and `node .../claude` count. A worker account the roster (`HOST USER MAXCONC`, wiki/plans/vps2-workers.md) places on other hosts only is flagged when it runs here or on another host. `--ps-file` now replaces only this host's ps.

## Research (Rule 7, 2026-12-30)
- Red Hat fapolicyd: allow-lists executables per system, enforced by fanotify; per-program, not per-account-per-host. https://www.redhat.com/en/blog/stop-unauthorized-applications-rhel-8s-file-access-policy-daemon
- Datadog guide: list processes off an allow-list across hosts, the same shape as this check (commercial). https://docs.datadoghq.com/security/cloud_security_management/guide/identify-unauthorized-anomalous-procs/
- GitHub search (web engine): kflowd, an eBPF process monitor, no allow-list of its own. https://github.com/tarsal-oss/kflowd
- Stack Exchange: a search of unix.stackexchange.com gave no match; serverfault.com and stackoverflow.com cannot be fetched by this tool. Reddit: asked via broker.
None of these does account-and-host rules for a few known hosts, so a small read-only ps check stays the simplest fit.

## Still open
- The dl-cf0c9398 sensor is still not in main; `list_procs` stays the one path until it lands (manager to accept on the card).
- Wiring into the guard timer and live remote runs need the manager (no ssh keys in worker accounts).
