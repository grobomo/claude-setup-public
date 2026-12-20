# How to cut a release (#1452, phase 6 of #1293)
<!-- Index: How to cut a release (#1452) || dry run, audit, waivers, rc, hotfix, promotion -->

Plan: [versioning-and-releases](../plans/versioning-and-releases.md).
Decision: [0115](../decisions/0115-prod-branch-and-releases.md).
This page names only flags the tools really have (checked in
`tools/cut-release` and `tools/run-release-audit`, #1297, #1298).
Do not cut v1.0.0 from this page alone: it is a major, so it
needs the deep review (plan phase 5) and the user's tap.

Run every command from the repo root on `main`.

## 1. When to cut

- MAJOR: upgrading needs a manual step (a gsu run, a config
  change, a data move) or a feature goes away. A change to a
  root-installed file since the last final tag forces a major
  (the tool lists the files and refuses minor and patch).
- MINOR: new features, no manual step.
- PATCH: fixes only, any time.
- Monthly cap on majors: not in the same calendar month as the
  previous major, and at least 28 days after it. The tool
  reads the tags and prints `REFUSED: reason` (exit 1).
- Nothing merged since the last final tag: refused.
- No tag yet: the base is 0.0.0, so the first major is
  `v1.0.0-rc1`.

## 2. Dry run first

    tools/cut-release minor

No flag means a dry run (`--dry-run` says it out loud). It prints
the next tag and the notes, and changes nothing. Notes are the
merged PR titles since the last final tag, plus a line
`rollback: safe` or `rollback: no`. Read them. Fix a
`REFUSED` line before going on.

## 3. Audit

    tools/run-release-audit v1.2.0

- Give the final tag name, `vX.Y.Z`.
- It writes `wiki/releases/vX.Y.Z-audit.md`: one row per item,
  pass, fail, waived or skip. Exit 1 means BLOCKED.
- Blockers: secrets in the tree, secrets in the git history,
  HIGH or CRITICAL advisories on pinned dependencies.
  Fix them. Never waive them.
- Other failures (links, missing docs, stale paths, ...) are
  listed, not blocking. Fix, or waive with a card.
- `--no-network` skips links and advisories (shown as skip,
  not pass). A skip is not a clean result: rerun online
  before a real release.
- `--root DIR` audits another tree.
- The tools do not commit the audit report. Add it to the
  release PR or the notes commit.

## 4. Waivers

Edit `wiki/releases/audit-waivers.txt`, one line per item:

    ITEM: reason and card number

`ITEM` is the row name in the report (for example
`external-links`). A waived row shows "waived" with the
reason. Use a waiver only with an open card for the fix.

## 5. Apply (minor and patch)

    git switch main
    git pull --ff-only
    tools/cut-release minor --apply

`--apply` needs `main` and no local edits to tracked files. It
writes `VERSION` and `wiki/releases/TAG.md`, commits them and
makes an annotated tag. It never pushes. The manager pushes:

    git push origin main TAG

## 6. Release candidate flow (majors)

1. `tools/cut-release major --rc` (dry run), then add `--apply`.
   This tags `vX.0.0-rc1`. A second run makes `-rc2`, and
   so on.
2. Run the full audit and the deep review on the rc commit.
3. Fix findings with normal PRs, then cut the next rc.
4. When an rc is good, `tools/cut-release major --apply`
   (no `--rc`) makes the final `vX.0.0` on the commit of
   the last rc. No new commit; the rc notes stay the notes.
   Without an earlier rc it refuses.
- `--rc` is only for majors.

## 7. Hotfix

    tools/cut-release patch --hotfix
    tools/run-release-audit \
      --fast v1.2.1

`--hotfix` is a patch, and the notes say "fast audit". `--fast`
runs only the three blockers (secrets and HIGH vulnerabilities).
The patch carries everything merged since the last release.

## 8. Rollback flag

`--rollback safe` or `--rollback no` sets the line in the notes.
Defaults: safe for minor and patch, no for a major. A human
passes `--rollback safe` on a major only when no data moves.
`no` means rolling back needs a written restore step.

## 9. Promotion (not built yet)

`tools/promote-release vX.Y.Z` is plan phase 4. It does not
exist yet, so a tag reaches only `main` for now. When built it
will fast-forward `prod` to the tag and file a deploy card.
Rollback will be to promote the previous tag. Update this
section when that tool lands.

## 10. What the user taps

- Only promotion reaches the user's app and customers, so it
  is a deploy card in "Needs approval". The user taps it. The
  manager never promotes alone.
- Until phase 4 exists, the user has nothing to tap for a
  release: tagging changes no running app.
- A major (and so v1.0.0) also needs the user's go-ahead
  after the deep review.
