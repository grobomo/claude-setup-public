# Plan: a dev and staging environment that mirrors prod (#3411)
<!-- Index: Dev and staging environment plan (#3411) || compares podman staging, separate host, CI-only, decision 0115 as is -->
Topics: deploy-and-services

Status: research and plan, 2026-12-26. Part of #1728. Installs nothing. Decision: [0237](../decisions/0237-dev-staging-environment.md).

## Question
Decision 0115 gives a `prod` branch and a second prod checkout, but no place to run a release candidate against a prod-shaped tree with fake outside services before the user taps deploy. What is the smallest environment that gives that?

## Host facts (this server, 2026-12-26, `free -m`, `df -h /`, `nproc`, `podman --version`)
- 2 CPUs, 2.4 GB RAM (about 0.9 GB available with workers running), 6.5 GB free disk of 29 GB.
- Podman 6.1.4 is already installed (rootless, user session).

## Options
```
Option         RAM   Disk  Isolation Upkeep
a podman here  high  med   medium    medium
b second host  none  none  high      high
c CI only      none  none  high      low
d 0115 as is   low   low   low       low
```
"none" = no cost on this server.

### (a) Rootless podman staging on this server
Containers run the prod tree (read-only mount of a release tag) with fakes for the board, GitHub and the model API.
- RAM: each service container adds its process memory; with 0.9 GB available, one small stack at a time at most (measured above; container overhead is small, see [podman docs](https://docs.podman.io/en/latest/)).
- Disk: images plus a copy of state; 6.5 GB free is enough for one base image and small state, not for many.
- Isolation: separate user namespace and network, but the same kernel and the same 2 CPUs, so a runaway test starves live workers (see worker-notes #2005 on host load).
- Upkeep: the image and the fakes must follow the prod tree.

### (b) A separate staging host
- RAM, disk: none here; a second machine costs money and needs the user (account, payment).
- Isolation: best. Upkeep: a second host to patch, back up and keep in sync (drift is the common failure, see community opinion).
- Not a worker job: needs the user.

### (c) CI-only ephemeral environments
- GitHub Actions runners are fresh per run and cost nothing here ([GitHub docs](https://docs.github.com/en/actions/using-github-hosted-runners/about-github-hosted-runners)). The repo tests already run there (CI takes 7-20 min).
- Limits: no long-lived tree, so nothing to look at by hand and no phone app check; a run proves tests, not the live feel.
- Upkeep: lowest, the workflow is the environment.

### (d) The 0115 plan as is
- Prod checkout plus `main` as dev, no staging. Cheapest. Gap: the first run of a release on a prod-shaped tree is the real prod.

## Community opinion (not official docs)
- Parity: a staging that drifts from prod loses trust; run the same image in both, differ only in environment values ([DeployHQ blog](https://deployhq.com/blog/keeping-development-staging-and-production-in-sync-with-deployhq), [Cortex](https://www.cortex.io/post/developer-environments-done-right)).
- Compose style: one base file shaped like prod, small per-environment overrides ([DEV Community](https://dev.to/beefedai/production-faithful-local-sandboxes-with-docker-compose-27d1)).
- Same server for staging and prod is debated; the usual caution is resource contention ([Traefik forum](https://community.traefik.io/t/opinion-manage-staging-and-production-envs-on-a-same-server/28838)).
- Small team: a single shared staging that is deployed often is enough ([dated 2015 post](https://dmitrypol.github.io/aws/2015/03/23/staging-prod-servers.html)).
- Reddit: not read here (no access). Asked via broker in the PR body (Reddit-query lines).
- Server Fault and DevOps SE: the search tool cannot reach Server Fault or Stack Overflow; not checked. Open gap.
- Topic plus github search: only blog results; no ready project to reuse found. Nothing to vet.

## Recommendation
Do (d) now plus (c) first, then (a) in the smallest form. (b) waits for the user and a reason (load that (a) cannot carry).

## Smallest first phase: card list
1. Define "prod-shaped fake": list the services and outside calls (board, GitHub, model API) that a staging run must fake. Plan page only.
2. A fake board and fake GitHub as local stubs on a high port, with one test each.
3. One compose-style file (podman) that starts the comms app from a prod tag against the stubs; run on demand, never as a timer.
4. A memory guard: refuse to start staging when available RAM is under a set limit.
5. A CI job that runs card 3 once per release candidate (option c reuse).
6. After 0115 cutover: a release step "run staging, then ask for the deploy tap".
