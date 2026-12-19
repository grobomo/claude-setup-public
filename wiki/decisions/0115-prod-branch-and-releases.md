# 0115: trunk plus a fast-forward-only prod branch; semver releases with an audit (#1293)
<!-- Index: 0115 Trunk plus fast-forward-only prod branch; semver releases with audit (#1293) -->

Topics: deploy-and-services

Status: accepted (manager decision). Building the prod tree and promoting each release need the user's approval (a deploy tap).

## Context
The user asked for versions, a prod and a dev branch, and a release process with a broad audit, with majors at most monthly (#1293). Today every merge to `main` reaches the live tree, including the user's phone app, within minutes (`tools/deploy-main`).

## Options
- (a) GitFlow, with long-lived dev and prod branches.
- (b) Trunk plus tags only.
- (c) Trunk (`main` = dev) plus a `prod` branch that only fast-forwards to release tags, and prod services run from a second checkout.

## Choice
(c). Semver from `v1.0.0`. A major means a manual upgrade step and is capped at one per calendar month, 28 days apart. The release audit covers the user's list; majors add a deep review by fresh subagents. Full design: [versioning-and-releases plan](../plans/versioning-and-releases.md).

## Why
- It meets the request (a prod and a dev branch) without the cherry-pick drift that practitioners report for (a). `prod` can never hold code that is not on `main`.
- Prod runs exactly the audited commit ("build once, promote everywhere").
- Manager and worker automation stays on dev, so pipeline fixes still go live in minutes.
- Sources: see the plan.
