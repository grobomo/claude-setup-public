# 0165: Fold same-owner timers into shared units (#1948)
<!-- Index: 0165 Timer fold: usage, guard, cert renewal, gh-limit folded; 13 left || accepted -->
Topics: deploy-and-services security

Status: accepted, 2026-12-21. Part of #1728, Phase 6 step 6b (X2: at most 12 keep timers).

## Context
`tools/inventory-timers --count` gave 17 keep timers. Four have a host timer that already runs several jobs with a cadence guard and one lock.

## Choice
Each folded job keeps its old command and cadence; the old timer is marked `fold` in wiki/inventory/timers.tsv and its installer now removes it.
- claude-usage-report -> weekly-report.timer (job, hourly slot, env file added to the unit).
- run-security-guard -> login-alerts.timer (job every 900 s, exit 1 = findings, so not a unit failure; exit 2+ fails the unit).
- renew-server-cert -> security-checks.timer (new 4th column "every_s" in the runner, 20 days, stamp written on success only).
- gh-limit-alert -> cleanups.timer (job every 600 s, 3 min timeout).
Each host keeps its `OnFailure=` and its one lock.

## Not folded (count stays 13, X2 needs 12)
- claude-guard-root-scan: a root system unit that runs `sudo -l -U` and `ausearch`. The login-root-jobs unit is sandboxed with a minimal capability set; merging would widen a root sandbox that cannot be tested without sudo. Needs a manager decision and a sudo plan.
- clean-own-tmp: runs once per worker user, so the claude user's cleanups timer cannot carry it.
- Ideas for the last one: retire merge-sweep with the router (Phase 5), or the root-scan fold above.

## Live steps (manager, after merge)
`tools/inventory-timers --plan` lists the disables. Installers re-run by deploy do the same for the four folded timers.
