# Plan: versions, a prod and a dev branch, and a release process
<!-- Index: Versions, prod and dev branch, release process || proposed, #1293 -->

Status: proposed 2026-12-17 (manager decision [0115](../decisions/0115-prod-branch-and-releases.md)); fresh-subagent review done 2026-12-17, findings applied (state split, live-tree consumers, per-tree deploy, root files, hotfix and rollback, rc tags).
Card: BOARD_REPO#1293.

## Goal (user, 2026-12-17, #1293)
"App is relatively functional and stable now, let's start versioning it and make a prod and dev branch" and "make a version release process which includes scanning code base for inefficiencies, vulnerabilities, logic errors, secrets, deep dive looking for inconsistencies, missing documentation, missing features, stale features, stale links, stale docs, etc. major releases may happen once a month at the most".

## Facts (checked 2026-12-17)
- `tools/deploy-main` (a timer) fast-forwards the live tree to `main` after every merge and restarts the services whose files changed, including `comms-app.service` (the phone app). Several merges a day reach the user's app within minutes.
- The manager and worker automation (router, secretary, hooks) also runs from the live tree. Fixes to it must reach live quickly, because a broken pipe idles the workers.
- `deploy-fleet.yml` runs only from `refs/heads/main`.
- No git tags, no VERSION file, no changelog.
- Audit parts that already exist: `scan-for-private-data.py` and the `leaks` CI job (secrets), `check-wiki-links.py` (internal links), `check-wiki-numbers`, `check-plan-phases`, `lint-processes`, `shellcheck-all-shell-files`, the `openscap` job, `list-wiki-review-pages.py` (nightly wiki review, #1288), `review-worker-pr`.

## Options
- (a) GitFlow: long-lived `dev` and `prod` branches, merges or cherry-picks between them.
- (b) Trunk only: `main` plus release tags, deploys pick a tag.
- (c) Trunk plus a `prod` pointer branch: all work merges to `main` (= dev). `prod` gets no commits of its own; it only fast-forwards to a release tag. The prod comms app runs from a second checkout that tracks `prod`.

## Choice: (c)
- It gives the user the prod and dev branches they asked for, without the cherry-pick drift that practitioners warn about in (a). `prod` can never hold code that `main` lacks.
- "Build once, promote everywhere": prod runs exactly the tagged commit that passed the audit.
- (b) has no branch for a service to follow, so every prod host would need its own "which tag" state.

## Design
- Branches:
  - `main` = dev. Unchanged: workers' PRs, CI, `deploy-main` to the live tree.
  - `prod` = the latest release. A GitHub ruleset allows only fast-forward and no deletion; a force push is allowed only for the release actor (bypass list), used for a rollback after the tap ([0122](../decisions/0122-rollback-force-push-after-tap.md), supersedes "no force push"). It moves only by `tools/promote-release vX.Y.Z --after-tap`, after the user's tap.
- What runs where:
  - `~/claude-setup` (live tree, `main`): manager and worker automation, plus a dev copy of the comms app on its own port with a "DEV vX.Y.Z+N" banner.
  - `~/claude-setup-prod` (new clone, `prod`): the comms app the user opens daily, on the current address and port.
  - `deploy-fleet` and the customer quickstart: use `prod` (or a tag). So fleet hosts and customers lag `main` by design, until the next promote.
  - Root-installed files (the gsu path) install from `main` only. `prod` never files gsu cards. A release that changes a root file is a MAJOR, since the user must run gsu.
  - Automation stays on dev on purpose: its users are the manager and workers, and it must be fixable within minutes.
- Version numbers: semver `vMAJOR.MINOR.PATCH`, starting at `v1.0.0` (the user calls the app stable). For this repo:
  - MAJOR: upgrading needs a manual step (a gsu run, a config change, a data move) or removes a feature. At most one per calendar month, and at least 28 days after the previous major. `cut-release` refuses otherwise.
  - MINOR: new features, no manual step.
  - PATCH: fixes only, any time. Hotfix path: a PATCH tag cut from `main` (it carries everything merged since the last release), with a fast audit (secrets and HIGH vulnerabilities only).
- Rollback: `cut-release` records `rollback: safe` or `rollback: no` in the notes. A major that moves data is `no`; rolling it back needs a written restore step.
- Release notes are built from merged PR titles since the last tag. Every title already starts with `#N`. A `VERSION` file at the repo root holds the version, and `wiki/releases/vX.Y.Z.md` holds the notes and the audit report.
- Promotion reaches the user's app and customers, so it is a deploy tap: the card goes to "Needs approval" and the user taps it. The manager never promotes alone.

## Release audit (the user's list -> check)
- secrets: private-data scan, full history leak scan.
- vulnerabilities: dependency pins vs OSV advisories, dnf updateinfo, OpenSCAP.
- stale links: internal link check, plus an external one (curl HEAD, rate-limited).
- missing docs: tools without a usage header, modules without a README, wiki pages not in the index.
- stale docs: pages naming paths that no longer exist, plan Status vs phases.
- stale features: files referenced nowhere, units installed but disabled.
- inconsistencies: check-wiki-numbers, process lint, plus the deep review.
- missing features: plan phases not built (`check-plan-phases`), open user cards older than the last release, plus the deep review.
- logic errors, inefficiencies: deep review (major only): one fresh subagent per module, findings become cards.

- MINOR and PATCH run the automatic checks only. MAJOR adds the deep review.
- Each finding is one of: fixed before the tag, a card plus a written waiver (not blocking), or a blocker.
- Secrets and HIGH vulnerabilities always block.
- The deep review is spread over the days before a major (token budget). It runs on the frozen candidate commit, which is a tag `vX.0.0-rc1`.

## Phases (each a worker-ok card unless marked manager)
1. `VERSION` file plus `tools/cut-release`: dry run by default. It writes the notes and refuses a major inside the monthly cap. Majors start as `vX.0.0-rc1` (more rcN after fixes); the final tag points at the last rc's commit. Records the rollback flag. Tests.
2. `tools/run-release-audit`: runs the automatic checks in the table and writes `wiki/releases/vX.Y.Z-audit.md` with pass, fail or waived per item. New checks: external links, OSV, missing docs, stale features. Tests with seeded bad files.
3. Prod tree (manager, needs the user): clone `~/claude-setup-prod` on `prod`, serve the prod comms app from it, move the dev app to a new port with the banner, add a ruleset on `prod`, and switch `deploy-fleet` to `prod`. Sub-steps:
   - State split: write a table of what the comms app reads (`PORT`, `TLS_PORT`, `STATE_DIR`, `comms-app.env`, `comms-people.env`, `claude-wake.env`, the browser/live dir). Shared on purpose: the board and GitHub. Dev gets its own unit, env file, `STATE_DIR`, `PORT` and `TLS_PORT`.
   - Live-tree consumers: list every file that names `~/claude-setup` (21+ in modules and tools, e.g. `snap-live-app`, `watch-verify`, `check-comms-app-browser`, the UX walk, `run-live-checks`). For each, decide dev, prod or both. Checks that confirm what the user sees get a `PROD_URL` setting, so Verify never passes on the dev app alone.
   - `deploy-prod`: `deploy-main` with `TREE` and `BRANCH` settings; the branch check reads `BRANCH`; its own `STATE_DIR`, lock and last-commit file; worker re-sync and steps 7b-7e stay dev-only; a fixed prod unit list (a unit runs from one tree only).
   - Docs and workflows: customer quickstart clones `prod`; `deploy-fleet.yml` ref check moves to `prod`.
4. (built, #1451) `tools/promote-release vX.Y.Z`: `--apply` checks and files the deploy tap card only (tag, commit, seen prod SHA); `--after-tap` re-checks all three, then pushes `prod`, then runs `deploy-prod`; anything moved is REFUSED with no push. Rollback = promote the previous tag with `--rollback` (notes say `rollback: safe`); it is a forced push (`--force-with-lease`), only inside `--after-tap`, so always user-approved (0122).
5. Deep review runner for majors: one subagent per module with a fixed prompt (logic, efficiency, consistency, missing features vs plan phases), findings to cards.
6. How-to `wiki/howto/cut-a-release.md` and the first release `v1.0.0`. It is a major, so it needs phase 5 first: rc1, full audit plus deep review, then the user taps promote.

## Tests (how we know it works)
- `cut-release --dry-run` on a tree with a major 10 days ago refuses with the reason.
- The audit on a seeded tree (fake key, dead link, tool without a header) reports each one.
- After phase 3: a merge to `main` that touches the comms app restarts only the dev app; the prod app keeps its version (shown on its footer).
- `promote-release` on a non-fast-forward target refuses.
- A seeded root-file change makes `cut-release` require MAJOR; `deploy-prod` never files a gsu card.
- The dev and prod apps run at once with separate state dirs; a chat sent on dev does not show in prod.

## Open (manager decides; the user may override)
- The dev app's port and how the user reaches it (likely a "DEV" link in the prod app's menu).
- Whether the wiki viewer also gets a prod copy (start: no).

Sources:
- Community opinion, Reddit r/devops: https://reddit.com/r/devops/comments/1sx4pwb/whats_the_best_versioning_flow/ and https://reddit.com/r/devops/comments/1tcprf8/whats_your_cicd_flow/ (trunk-based plus tags, long-lived dev/prod branches called an anti-pattern, semver with generated notes, build once and promote).
- Release checklist examples (blogs, weak evidence): https://safeguard.sh/resources/blog/security-checklist-for-every-release and https://open-nudge.github.io/comver/latest/template/release-your-project/checklist
- Semantic Versioning 2.0.0: https://semver.org/
- Stack Overflow and Server Fault could not be searched (blocked for the search tool).
