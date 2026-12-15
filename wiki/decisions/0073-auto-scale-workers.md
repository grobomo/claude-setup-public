# 0073: auto-scale workers by RAM (draft, #636/#639)

Status: draft (proposed; the manager accepts or changes it).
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

## Choice (proposed)
Option 2, in phases: measure, then gate, then earlyoom.

## Why
- The gate fixes the cause (too many starts) and needs no
  sudo, package or reboot.
- earlyoom is small (MIT, EPEL), works on MemAvailable and
  swap, and community opinion favors it on swap-poor small
  servers. oomd is the distro default for desktops, with PSI.
- Community opinion is labeled as such in the plan; Reddit was
  not checked yet (asked via broker).

## Consequences
- earlyoom is a new third-party part: rule 6 review, an entry
  in inventory/dependencies.md and a gsu plan before install.
- The router needs memory numbers; phase B measures them.
- Revisit if the server grows or `psi=1` is enabled.
