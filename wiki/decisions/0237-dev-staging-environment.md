# 0237: Staging = CI first, then on-demand rootless podman here (#3411)
<!-- Index: 0237 Dev and staging environment || proposed, extends 0115 -->
Topics: deploy-and-services

Status: proposed, 2026-12-26. Part of #1728. Extends [0115](0115-prod-branch-and-releases.md); does not change it.

## Context
0115 builds a `prod` branch and a second prod tree. There is no pre-prod run on a prod-shaped tree. The host has 2 CPUs and about 0.9 GB free RAM, so a permanent staging stack would starve the live workers.

## Options
- (a) Rootless podman staging on this server.
- (b) A separate staging host.
- (c) CI-only ephemeral environments.
- (d) 0115 as is.
Comparison on RAM, disk, isolation, upkeep: [plan](../plans/dev-staging-environment.md).

## Choice
(d) now. Then (c) first and (a) on demand only (started by hand or by the release step, never a timer, with a RAM guard). (b) only if (a) proves too heavy, and it needs the user.

## Why
- Free on this host: (c) costs no local RAM; (a) is held to one run at a time.
- Parity advice from practitioners (community opinion, in the plan): same image, only env values differ; a prod-shaped fake tree satisfies that.
- (b) is the best isolation but costs money and upkeep and needs the user.
- Reddit and Server Fault were not read; revisit if the Reddit summary disagrees.
