# How to cut a release (#1452)
<!-- Index: How to cut a release (#1452) || cut-release, audit, promote; phase 6 of #1293 -->

Plan: [versioning-and-releases](../plans/versioning-and-releases.md). Tools: `tools/cut-release`, `tools/run-release-audit`, `tools/promote-release`. Tools print their own flags with `-h`; this page only says when to use them.

Do not cut `v1.0.0` from this page alone: it is a major, so it needs the deep review and the user's tap.

## 1. When to cut
- PATCH: fixes only. Any time.
- MINOR: new features, no manual step for the user.
- MAJOR: upgrading needs a manual step (a gsu run, a config change, a data move) or a feature is removed. At most one per calendar month, and at least 28 days after the previous major. `cut-release` refuses otherwise.
- A change to a root-installed file since the last final tag forces MAJOR (the tool lists the files).
- "Nothing merged since the last tag" is refused.

## 2. Dry run first
Default is a dry run: it prints the next tag and the notes, and changes nothing.

```
tools/cut-release minor
```

Read the tag and the notes. A line starting `REFUSED:` says why (exit 1). Notes are the merged PR titles since the last final tag.

## 3. Audit
```
tools/run-release-audit v1.2.0
```

It writes `wiki/releases/v1.2.0-audit.md` (pass, fail, waived or skip per item) and exits 1 on a blocker. Blockers: `secrets`, `history-secrets`, `high-vulns`. They can never be waived.

Flags:
- `--fast`: blockers only (hotfix).
- `--no-network`: links and advisories show "skip", never a silent pass.
- `--root DIR`: audit another tree.

Network errors are "skip". Only a real answer fails.

## 4. Waivers
A non-blocker "fail" can be waived. Add a line to `wiki/releases/audit-waivers.txt`:

```
ITEM: reason and card #N
```

ITEM is the audit item name, for example `external-links`. File a card for the finding too. Re-run the audit: the row shows "waived".

## 5. Tag it
```
git fetch origin
W=$(mktemp -d)
git worktree add --detach $W/r origin/main
cd $W/r
tools/cut-release minor --apply
```

Run in a temp worktree at `origin/main` (detached HEAD, clean tree), never a pull in the live tree: a pull there skips deploy-main's restarts for the pulled merges. `--apply` also works on branch `main`, and refuses a detached HEAD that is not `origin/main`. After the audit, push with the hint it prints (`git push origin HEAD:main TAG`), then `git worktree remove --force $W/r`. It writes `VERSION` and `wiki/releases/TAG.md`, commits, and makes an annotated tag. It never pushes: the manager pushes the commit and the tag.

Order: dry run, `--apply`, audit on the tagged tree, push. Promote refuses a tag with no audit file or with a "fail" row.

## 6. Major: the rc flow
1. `tools/cut-release major --rc` makes `vX.0.0-rc1`. `--rc` is only for majors.
2. Run the full audit on the rc. Then the deep review (one fresh subagent per module, findings become cards in Parked):

```
tools/run-deep-review v2.0.0-rc1
```

It reviews 3 modules per run (`--max N`), so repeat it over several days; done modules are skipped. `--dry-run` shows the plan and calls no reviewer. Its findings are added to the audit file, which you commit.
3. Fix findings on `main`, then cut `--rc` again for rc2, and so on.
4. `tools/cut-release major` (no `--rc`) tags `vX.0.0` on the commit of the last rc. No new commit; the rc notes stay the notes.

A release candidate cannot be promoted.

## 7. Hotfix
```
tools/cut-release patch --hotfix
tools/run-release-audit --fast v1.2.1
```

A hotfix is a PATCH cut from `main`, so it carries everything merged since the last release. The fast audit checks secrets and HIGH vulnerabilities only. `--hotfix` is only for `patch`.

## 8. Rollback flag
The notes carry `rollback: safe` or `rollback: no`. Default: `safe` for minor and patch, `no` for a major. If a major moves no data, pass `--rollback safe`. If a minor or patch moves data, pass `--rollback no`. A release marked `no` needs a written restore step before it can be rolled back.

## 9. Promote
Promote moves the `prod` branch to the tag. It reaches the user's app and customers, so it is a deploy tap.

```
tools/promote-release v1.2.0
tools/promote-release v1.2.0 --apply
```

The first is a dry run. `--apply` re-checks the tag, the audit and that `prod` can fast-forward, then files the deploy tap card in "Pending approval". It never pushes `prod`. After the user's tap the handler runs `--after-tap`, which re-checks, pushes `prod`, then runs `deploy-prod`. Anything that moved since `--apply` is REFUSED, with no push.

Rollback: `tools/promote-release v1.1.0 --apply --rollback`. Allowed only for a tag whose notes say `rollback: safe`. The push is a forced one, after the tap only (decision 0122).

`tools/deploy-prod` and the prod tree (phase 3 of #1293) are not built yet. Until then `--after-tap` ends with "deploy-prod not installed" before any push.

## 10. What the user taps
One card in "Needs approval": "Promote vX.Y.Z". Its notes list the changes and the audit result. The user taps ok to deploy, or problem to stop. The manager never promotes alone.

Tap ok only when the audit has no fail row.
