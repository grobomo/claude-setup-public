# 0073: auto-scale workers by RAM (#636/#639)
<!-- Index: 0073: auto-scale workers by RAM (#636) || admission gate + earlyoom -->

Status: accepted 2026-12-15 by the manager (#639).
Plan and sources: [auto-scale-workers](../plans/auto-scale-workers.md).

## Context
The server has 2.4 GB RAM, 513 MB swap and 2 CPUs. Workers
(claude plus tests) use a lot of memory; too many at once
thrashes the box. The kernel has PSI compiled in but switched
off (`psi=1` missing), so pressure-based tools cannot work yet.

## Options
1. Fixed worker count (today). Simple; wastes RAM when idle,
   and does not protect against spikes.
2. Admission gate in the router on MemAvailable, plus a
   percentage OOM daemon (earlyoom) as backstop.
3. systemd-oomd (PSI): needs `psi=1` and a reboot, per-unit
   ManagedOOM settings, and the docs warn it reacts slowly
   without swap.
4. An off-the-shelf memory-aware scheduler (Slurm, Kueue, GNU
   parallel --memfree): no fit found for 3 workers on one box;
   heavy or unverified.

## Choice
Option 2, in phases: measure, then gate, then earlyoom.

## Why
- The gate fixes the cause (too many starts) and needs no
  sudo, package or reboot.
- earlyoom is small (MIT, EPEL), works on MemAvailable and
  swap, and community opinion favors it on swap-poor small
  servers. oomd is the distro default for desktops, with PSI.
- Community opinion (Reddit, via the quarantined reader,
  2026-12-15; thin): r/linux threads on earlyoom are positive
  (incl. a Fedora 32 proposal to enable it by default); OOM
  freezes are a common complaint. r/linuxadmin and r/sysadmin
  had nothing on point. Not official docs.

## Consequences
- earlyoom is a new third-party part: rule 6 review, an entry
  in inventory/dependencies.md and a gsu plan before install.
- The router needs memory numbers; phase B measures them.
- Revisit if the server grows or `psi=1` is enabled.
