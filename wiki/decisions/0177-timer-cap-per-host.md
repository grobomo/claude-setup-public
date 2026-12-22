# 0177: Timer cap counts the main host only (#2215)
<!-- Index: 0177 Timer cap per host: VPS timers counted apart, deadman-check stays on the VPS || accepted -->
Topics: deploy-and-services

Status: accepted, 2026-12-22 (manager, rule 0069). Part of #1728, X2 (at most 12 keep timers). Refines 0165.

## Context
#2208 marked deadman-check.timer `fold` and restore-preflight.timer `fold` so the keep count stayed at 12. Both are VPS user timers (modules/restore/install-vps-user-units.sh). The deadman alerts when the main host stops, so it cannot share a timer with anything on the main host.

## Options
1. Fold the VPS timers into main-host timers. Meets the count, but the deadman would die with the host it watches.
2. Count per host: the cap of 12 applies to main-host keep timers; VPS timers carry a `host vps` mark and are counted apart.

## Choice
Option 2. `wiki/inventory/timers.tsv` has an optional 4th column `host` (default main). `tools/inventory-timers --count` counts keep timers with host main; `--count-host HOST` counts one host.

## Why
The deadman must run on a different host from the one it watches. The cap exists to limit main-host timer sprawl, so it counts that host.
