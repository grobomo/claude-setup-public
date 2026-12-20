# 0062 Install remote workers with a vps-builder role (#319)
<!-- Index: 0062 Install remote workers with a vps-builder role (#319) || accepted -->

Status: accepted 2026-12-14 (manager decision; user away, #319 asked for two workers on VPS2)

## Context
Plan `wiki/plans/vps2-workers.md` step 3 needed root on VPS2: packages, worker users, the `ctl` account, sudoers, slices, the `worker-ctl` key line. Fleet changes already run from CI (deploy-fleet, environment `fleet`, one approval per run; #68).

## Options
A. A gsu sudo window on VPS2 with a hand-run sudo plan.
B. An ansible role in vps-builder, run by deploy-fleet.

## Choice
B: role `vps_remote_workers`, tag `remote_workers`.

## Why
- Repeatable and tested in CI (AlmaLinux 10 + Debian 12), including drift repair and refusals; a hand run is not.
- Same approval gate as every other fleet change; no new sudo rights here.
- The only new secret is a public key (`FLEET_WORKER_CTL_PUB`).
- Packages: git, tmux, acl from the base repos. No EPEL: `gh` is installed per worker user from the verified release tarball (as on this server, `wiki/inventory/dependencies.md`), so no third-party repo is added as root.
- The sudoers file is checked by `visudo -cf` before it is written; a bad rule fails the run instead of breaking sudo.
