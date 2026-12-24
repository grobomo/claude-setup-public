# 0195: deploy-main retires the units in retired-units.d (#2574)
<!-- Index: 0195 deploy-main retires the units in retired-units.d -->
Topics: deploy-and-services

Status: accepted, 2026-12-23. Part of #1728. Extends 0191 (it does not supersede it).

## Context
Only the two installers (install-continuous-work.sh, install-worker-user-units.sh) read retired-units.d. tools/deploy-main had no retire step, so after a fold merged, the old timer kept running on the manager host until someone re-ran an installer.

## Options
1. Re-run the installers from deploy-main. Heavy, and they also enable and render many other units.
2. One small script, retire-units.sh DIR UNIT_DIR, run by deploy-main at every deploy (step 7g). Warn only.
3. Leave it to a by-hand step. Missable (the 0167 problem).

## Choice
Option 2. The script validates each name (^[a-z0-9][a-z0-9-]*$), so a bad line cannot remove a file outside UNIT_DIR, and it is idempotent: a second run prints nothing and skips daemon-reload. A failure only warns; retiring an old timer is never worth a rollback. The installers are not changed here (open PR #2571 touches them); a later card can switch them to this script.
