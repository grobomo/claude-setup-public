# Plan: priority from the issue field, default P3 (#134)

Status: steps 1-5 done 2026-12-10. Step 6 waits on
the user.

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
3. Migrate: `tools/copy-priority-labels-to-field`
   (`--dry-run` first). Most urgent P label, else P3;
   never overwrites a set value. Ran 2026-12-10:
   126 set, 1 kept. Labels left in place.
4. Read: secretary and comms-app read
   `issue_field_values` from the issues they already
   fetch (no extra call). Then P labels, then P3.
5. Write: the new-card form creates the issue, then
   sets the field (`POST .../issue-field-values`).
   The field id is learned from listed issues. If it
   is unknown or the write fails, a P label is added
   instead, so a priority is never lost.
6. Later (user's choice): remove P labels.

## Tests
- secretary: field beats label (22f).
- comms-app: PR1 (field beats label, id learned),
  N6 (field set, no P label), N6b (fallback label).
- copy tool: 10 checks with a fake gh.
- Mutants caught: ignore field, always label,
  no fallback, no id learning.

## Sources
- https://docs.github.com/en/graphql/reference/issues
- https://docs.github.com/en/rest/issues/issue-field-values
- `gh api --help`: `key[][subkey]=value` arrays.
