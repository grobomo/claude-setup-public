# Plan: priority from the issue field, default P3 (#134)
<!-- Index: Priority from the Project field, default P3 (#134) || building -->

Status: done 2026-12-10 (all steps).

## Before
- Priority = issue labels P0..P4. Unlabelled = P2
  (comms-app `prio()`, secretary `COALESCE(prio, 2)`).
- New-card form preselected P2.
- Labels in the comms repo: P1 4, P2 32, P3 8, P4 1;
  about 80 issues had none.
- The user added a "Priority" field.

## Finding: it is an issue field, not a Project field
The Project shows a "Priority" field with no options
(`isIssueField: true`). The real field lives on the
repo owner: GraphQL `repository.issueFields`, options
P0..P4 already present. REST issue objects carry it
in `issue_field_values`. See wiki/lessons.md.

## Steps
1. Default P3: form preselect, `prio()` fallback,
   secretary fallback and docs. Tests first. Done.
2. Field options: nothing to do (they exist on the
   issue field).
3. Migrate: `tools/copy-priority-labels-to-field` (removed by #1023, one-shot, done; see git history)
   (`--dry-run` first). Most urgent P label, else P3;
   never overwrites a set value. Ran 2026-12-10:
   126 set, 1 kept. Labels left in place.
4. Read: secretary and comms-app read
   `issue_field_values` from the issues they already
   fetch (no extra call). Then P labels, then P3.
5. Write: the new-card form creates the issue, then
   sets the field (`POST .../issue-field-values`).
   The field id is learned from listed issues (or
   from the 50 newest issues on a fresh start). If
   the write fails, the form shows "#N made,
   priority not set" (step 6 removed the label
   fallback).
6. Remove P labels (user, 2026-12-10). The 5 label
   definitions P0..P4 were deleted in the comms repo
   (that removes them from every issue). Checked
   first: all 45 labelled issues had the same value
   in the field. Readers still accept a P label as a
   fallback (harmless; none exist).

## Tests
- secretary: field beats label (22f).
- comms-app: PR1 (field beats label, id learned),
  N6 (field set, no P label), N6b (write fails:
  error, no label), N6c (fresh server learns id).
- copy tool: 10 checks with a fake gh.
- Mutants caught: ignore field, always label,
  no fallback, no id learning. Step 6: label
  fallback back, id learning on a fresh server.
- Item 374 (P shown left of each title, after
  the dot): PL1 checks list p values and the
  span order. Mutants: fixed p, span removed.

## Sources
- https://docs.github.com/en/graphql/reference/issues
- https://docs.github.com/en/rest/issues/issue-field-values
- `gh api --help`: `key[][subkey]=value` arrays.
