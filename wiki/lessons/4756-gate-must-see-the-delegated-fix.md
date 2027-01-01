# Lesson: a gate that waits for a page must also count the open delegation that will write it (#4756)
<!-- Index: Lesson: gate must see the delegated fix (#4756) -->
Topics: workers testing

The correction gate held the manager's Stop until an RCA page with `Correction: TIME` reached an origin branch. The manager cannot create that page (hand-work guard), so the only way out was a worker PR, and the manager looped and grew context meanwhile (RCA 0174).

- A gate that demands an artifact the blocked actor cannot make must accept "delegated and still open" as cover (`delegate_covers` in modules/claude/continuous-work/user-corrections.py: an open delegate row with the exact `Correction: TIME` line; a `--done` row ends it).
- A queue needs an owner per kind: tools/secretary-kind-owners.map plus tests/test_secretary_kind_owners.py fail when tools/secretary queues a kind with no owner row.
- Source: #4756, RCA 0174.
