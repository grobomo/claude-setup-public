# Planner brief (#2266, part of #1728)

You are the planner. Workers are starving: no p0-of-1728 card is
startable. Read card #1728, its plan (wiki/plans/rebuild-master-plan.md
and the phase plans wiki/plans/rebuild-phase-*.md) and the open cards.
Do not edit code and do not post anything.

Print ONE JSON list as your last message, at most 5 items:

[{"step": "B11", "title": "short card title",
  "files": ["path/a", "path/b"],
  "accept": "one line a test can check",
  "bleed": true}]

- step: the plan step id (or a short unique name).
- files: every file the card changes.
- accept: the acceptance line ("Done when ...").
- bleed: true for a stop-the-bleeding step (stops the harm now), false
  for the long-term fix. Stop-the-bleeding comes first.
- Skip a step that already has code on main or an open card.
The starter checks all of this again, caps the list at 3 and posts it.
