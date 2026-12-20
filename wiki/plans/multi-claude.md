# Plan: more than one Claude on the same projects
<!-- Index: Multi-Claude: several Claudes on the same projects || draft, #68 -->

Status: superseded: parked as a draft; later plans built it (more-workers.md, vps2-workers.md, decision 0088). Card #68.

## Goal (user, #68)
"you will be responsible for getting VPS deployed and new claude
instance running there. Then we need to consider how two claude
instances could work on the same projects together. Would you share
the same secretary to dispatch tasks? What about with three claudes?
... build and test a good system, and fine tune or rebuild as needed
... I want to be able to get back to how we have it now at least".

## Hard requirement
One switch back to today's setup (one Claude, one secretary). Every
step must keep that path working and tested.

## Questions to answer before building
- Dispatch: one secretary hands out cards (a lock per card, e.g. an
  "assigned:NAME" label), or each Claude has its own queue?
- Same repo, two writers: branches per Claude + merge, or one owner
  per project?
- sudo/gsu: per server; the user runs gsu on each.
- Usage: two Claudes share one weekly limit (#72).

## Steps
1. Research first (rule 7: Reddit + "github" search for existing
   multi-agent coordination projects).
2. VPS2: deploy user (decided), admin user, key-only SSH, CIS.
3. Claude on VPS2 as its own Unix user (same design as #8).
4. Two-Claude trial on one small project; then the rollback test.
