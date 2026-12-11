# Plan: priority from the Project field, default P3 (#134)

Status: building 2026-12-10. Step 1 done (this change).

## Today
- Priority = issue labels P0..P4. Unlabelled = P2
  (comms-app `prio()`, secretary `COALESCE(prio, 2)`).
- New-card form preselects P2.
- Labels in the comms repo: P1 4, P2 32, P3 8, P4 1;
  about 80 issues have none.
- The user added a Project field "Priority" (single
  select), no options yet, no values set.

## Steps
1. Default P3: form preselect, `prio()` fallback,
   secretary fallback and docs. Tests first.
2. Field options P0..P4 via `gh api graphql`
   (`updateProjectV2Field`; reversible).
3. Migrate: each Project card with a P label gets the
   same field value; cards without a label get P3.
   Script with `--dry-run`, log in the changelog.
4. Read: `tools/board` snapshot writes the priority;
   comms-app and secretary read it from there.
   Labels stay the fallback for issues not on the
   Project (other repos).
5. Write: new-card form sets the field, not a label.
6. Later (user's choice): remove P labels from the
   comms repo issues.

## Tests
- Snapshot line with priority parsed; label fallback;
  unset = P3. Mutation on a copy for each.
