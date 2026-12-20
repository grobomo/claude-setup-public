# Plan: organize the project by function (#1421, from #1418)
<!-- Index: Plan: organize the project by function || #1421 -->

Status: planned. Plan only: this PR moves no file. Draft decision: [0132](../decisions/0132-function-groups-one-group-per-file.md). Table of every tool, module and timer with its proposed group: [organize-by-function-manifest.md](organize-by-function-manifest.md).

## Goal

Today 130 files sit flat in tools/ (plus 3 directories), 19 top-level module folders hold about 50 sub-modules, 54 timers and 55 services point at those paths, and 167 tests sit in tests/ (plus 197 registrations in tools/local-tests.d). A reader cannot tell what the system does, only what each file is called. Goal: six functional groups, every file in exactly one, a generated one-page map, and a safe way to move later.

## Reading of the groups

The card names six groups (from #1418) but not their meaning. My reading, to be confirmed in the ADR review:

- temporal: things that exist because of time: cadence jobs, digests, reminders, audits, reflections, watchers that wait for a trigger.
- resiliency: keep the server and data safe and alive: backup, hardening, monitoring, security, keys, limits, recovery.
- coding: turn a change into running code: CI, tests, lint, review of PRs, merge, deploy, release.
- organization: know what is to be done: board and cards, plans, wiki, decisions, lessons, the changelog.
- sharing: talk to the user and others: comms app, secretary, wiki viewer, browsing, social secretary.
- agent management: run the Claude workers: routing, accounts, identities, usage, alarms, agent firewall, research.

Open risk: if the user meant something else by "temporal", only the labels in the manifest change, not the design.

## Design

### 1. Manifest and its check (phase 1)

One file, `groups.tsv` at the repo root: `PATH-OR-GLOB<TAB>GROUP`. Rules:
- Every tracked file under tools/, modules/ and tests/ must match exactly one line. Most-specific path wins; two lines of equal specificity that disagree fail.
- A line may be a directory (`modules/backup/`): all files below inherit it unless a longer line overrides it. That keeps the file at about 150 lines instead of 800.
- Timers and services inherit from the job they start (the service's ExecStart target), not from a group of their own. The check reads ExecStart and fails if the manager tagged the timer differently from its job.
- Tests inherit from the tool they test: `tests/test_NAME.sh` takes the group of tool NAME; about 108 of the 167 match by name today, the rest need an explicit line. Registrations in tools/local-tests.d follow the test they name.
- Check: `tests/test_manifest_groups.sh`, registered in tools/local-tests.d, so it runs in the pre-push hook and CI. It fails when a new file has no group, a line names a group not in the list, or a line matches no file (stale). The failure message prints the line to add.
- A directory that mixes groups is a smell: modules/claude/continuous-work (62 files, timers in 6 groups) and modules/claude/role-agents are the two to split in phase 2.

### 2. Generated map page (phase 1b)

`tools/build-system-map` reads groups.tsv plus a one-line purpose per entry (the first docstring/comment line, which tools already carry; a module's README first line) and writes `wiki/system-map.md`: six sections, one line per part: `name: what it does -- why it exists (#card)`. Phone rules (wiki/ux-principles.md): short lines, no wide tables, group headings first. The page is generated and checked in; a test regenerates it and diffs, so it cannot go stale. Entries with no purpose line fail the test, which also fixes the worst-documented scripts.

### 3. Moves (phase 2 onward)

Target layout options:
- (a) `groups/<name>/{tools,modules,tests}`. Clear, but renames everything at once; ~800 references (unit files, docs, hooks, tests, lessons).
- (b) Keep tools/ and modules/; add subfolders `tools/<group>/`, `modules/<group>/`. Same churn for tools, less for modules.
- (c) Do not move at all: manifest and map only. Zero risk; the folders keep misleading.

Choice: (c) first, then (b) in small batches, one group per PR, starting with the smallest and most self-contained (sharing, then temporal). (a) is rejected: it breaks every `%h/claude-setup/tools/...` path in 55 units in one go. Moves can stop after any batch with a working system.

Old paths keep working: for each moved file leave a symlink at the old path (git tracks symlinks; the repo already has "Moved to ... kept so old paths work" stubs for cl, claude-unattended and reddit, #42, #43). A script that finds its helpers with `dirname $0` must resolve symlinks (`readlink -f`); the batch's test runs each moved tool through its old path and its new path. Python `-I` scripts import siblings by path, so those get a path check in the same test. After two quiet weeks and a grep showing no old path in units, hooks, docs or tests, a second PR deletes the symlinks.

Followers, per batch: (1) unit files: `sed` the ExecStart paths; units are installed by the module installers, so deploy-main must reinstall and `daemon-reload`; until then the symlink serves the old path. (2) deploy-main and swap-live-tree: they copy the tree; both stay path-agnostic, and run-live-checks gets a check that every unit's ExecStart exists. (3) Hooks: tools/enable-pre-push-hook and the pre-push hook call tools/run-local-tests by path, which stays a symlink. (4) CI: tools/select-ci-jobs maps changed paths to jobs; its path table moves with the folders, and a test fails on a path no job claims. Workflow files cannot be pushed by workers (wiki/worker-notes.md); any change goes under "## Needs the manager". (5) Protected paths (tools/check-protected-paths) must list the new paths in the same PR, or a move would silently unprotect a file.

Rollback: each batch is one PR, so `git revert` of its merge commit restores the layout; because the symlinks are kept for the whole period, a half-deployed state works either way. deploy-main's own rollback (#289) covers the live tree. Never move and change content in the same commit, so `git log --follow` and revert stay clean.

### 4. Where agent management sits

Recommendation: its own group. Reasons: (1) it is the largest cross-section of the code (30 of 130 tools, 11 modules), so as a tag it would sit on a third of everything and say nothing; (2) its parts share one failure mode and one owner (the manager keeps workers alive), unlike a tag whose members have unrelated reasons to change; (3) the rule "one group per file" stays simple, as a tag needs a second axis and a second check; (4) the real cross-cutting facts (protected, root-run, needs-sudo) are already tracked elsewhere (tools/check-protected-paths, gsu plans), so no tag is missing. Cost: some files serve two groups (route-merge-green-prs routes workers and merges PRs). Rule for those: the group of the main reason it was written; the purpose line may mention the other.

## Research (rule 7)

- Package by feature vs by layer: sources agree that feature grouping gives better cohesion and encapsulation for growing code and layers suit small apps; the usual advice is features on top, layers inside; the drawback is that "what is a feature" is subjective. That is the same trade-off as our groups: we group by function (feature-like) and keep the flat tool names inside. Sources: [Package by feature, not layer (Hauer)](https://phauer.com/2020/package-by-feature/), [Package by Layer vs Package by Feature](https://medium.com/sahibinden-technology/package-by-layer-vs-package-by-feature-7e89cde2ae3a), [layered feature hybrid](https://proandroiddev.com/package-by-type-by-layer-by-feature-vs-package-by-layered-feature-e59921a4dffa), [package by feature is demanded](https://dzone.com/articles/package-by-feature-is-demanded). No Stack Exchange thread came up in search (the search tool could not filter to it); that is a gap, not a finding.
- Existing GitHub projects: the project-project repo (ProjectProjectOrg, its PR 242) regroups a monorepo from technical-layer folders to feature boundaries, with a staged migration; [analytics-monorepo](https://github.com/Max-Garza/analytics-monorepo) groups by task type with shared scripts in one folder; [multilanguage-monorepo folder structure](https://github.com/push-based/multilanguage-monorepo/blob/main/docs/folder-structure.md) groups by domain. None is a pure ops-scripts repo; all moved incrementally. That supports "manifest first, moves in batches".
- Reddit: two queries (r/ExperiencedDevs, r/devops) came back with unrelated posts only (titles, no thread text). Nothing usable on package-by-feature or symlink shims; the plan rests on the repo's own stubs (#42, #43) and the docs above. The one general hint, move in small batches and run checks after each, is already the plan's batch rule.

## Phases

1. Manifest `groups.tsv` (from the draft table) and `tests/test_manifest_groups.sh`, registered in tools/local-tests.d.
2. `tools/build-system-map` and generated `wiki/system-map.md`, with a staleness test; link it from wiki/README.md.
3. Split modules/claude/continuous-work and role-agents by group (new sub-folders only, no renames elsewhere), symlinks left.
4. Move sharing (tools and modules) with old-path symlinks and the old-path test.
5. Move temporal, then organization, coding, resiliency, agent-management, one PR each.
6. Remove the symlinks after the quiet period; update docs.

## Not in this PR

No file moved, no manifest enforced, no unit changed. The decision record 0132 is a draft (status proposed): the manager accepts it by merging the first phase that depends on it.
