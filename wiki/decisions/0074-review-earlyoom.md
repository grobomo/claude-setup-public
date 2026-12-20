# 0074: Rule 6 review of earlyoom (#661, phase D of #636)
<!-- Index: 0074: rule 6 review of earlyoom (#661) || proposed -->

Status: accepted (manager, 2026-12-15). Follows decision 0073
(earlyoom, not systemd-oomd). Plan:
[auto-scale-workers](../plans/auto-scale-workers.md).

## Context
Decision 0073 picked earlyoom as the memory backstop. Global rule 6
says review any new software before install. Nothing is installed
by this change: it adds the script, tests and a sudo plan.

## Review (facts checked on this machine, 2026-12-15)
- Source: EPEL 10 package `earlyoom-1.9.0-1.el10_2.alma_altarch`
  (`dnf info earlyoom`; repo "epel"). Upstream:
  [rfjakob/earlyoom](https://github.com/rfjakob/earlyoom), MIT,
  v1.9.0 released 2025-09-16 (README, per the plan page).
- Integrity: rpm downloaded (not installed) to a scratch dir;
  `rpm -qp` shows signature RSA/SHA256, key ID `b620c02335d447a6`
  (AlmaLinux packaging). rpm sha256
  `7da9913d678712051748c05145e21340ae12b89f1a5927ffb782597d46d52408`.
- Contents (`rpm -qlp`): `/usr/bin/earlyoom`, one systemd unit,
  `/etc/default/earlyoom`, man page, docs. Scriptlets only call
  `systemd-update-helper` for the unit. Nothing else.
- Permissions: the unit runs as a DynamicUser with only CAP_KILL
  and CAP_IPC_LOCK, `PrivateNetwork=true`, `IPAddressDeny=any`,
  `ProtectSystem=strict`, `ProtectHome=true`, `MemoryMax=50M`. It
  has no network and no file write access.
- Dependencies (`rpm -qpR`): libc, systemd, /bin/sh. The package is 40 kB.
- Advisories (manager, 2026-12-15): none found. GitHub
  security advisories for rfjakob/earlyoom: 0; OSV query
  (ecosystems AlmaLinux, Debian): empty; NVD keyword
  "earlyoom": 0 CVEs.
- Pin: the setup script installs `earlyoom-1.9.0` exactly.

## Choice
Install earlyoom 1.9.0 with
`modules/system/maintenance/setup-earlyoom.sh` through the gsu
approval queue (`wiki/queue/661.steps`). Rollback is the same
script: `rollback`.

## Why these settings
- `-m 8,4 -s 30,15`: SIGTERM when available memory is under 8%
  and free swap under 30%; SIGKILL under 4% and 15%. Both must
  be low (man earlyoom), so a box with idle swap is left alone.
  On 2.4 GB RAM, 8% is about 190 MB. Judgement call; tune from
  the memory-pressure health check (#638).
- `--avoid` sshd, systemd, journal, logind, dbus-broker, chronyd,
  NetworkManager, auditd, crond: keeps the box reachable. Names
  are the process `comm`, at most 15 characters.
- `--prefer` test tools (pytest, shellcheck, browsers): losing a
  test run is cheap; losing a claude worker loses a card.
- The manager's services: earlyoom cannot avoid a cgroup, only a
  process name, and the router runs under interpreters (bash,
  python), so a name cannot protect it. Instead a drop-in on
  `user@UID.service` sets `OOMScoreAdjust=-500` (inherited by
  its children, systemd.exec(5)) and one on `user-UID.slice`
  sets `MemoryLow=400M` (systemd.resource-control(5)).
  earlyoom picks by oom_score, which includes the adjustment.
  These reach running services only after the user manager
  restarts (reboot).

## Community opinion
Not re-checked for this record; see 0073 and the plan page.
Reddit: asked via broker (query in the PR body).

## Consequences
- New third-party part: row in `wiki/inventory/dependencies.md`.
- Update policy: no release younger than 7 days.
- Not verified live: no sudo here, so the real unit start, the
  drop-in effect and a real kill were not run. Tests use fakes.
