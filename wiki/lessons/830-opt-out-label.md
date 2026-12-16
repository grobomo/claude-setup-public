# Lesson: flip a gate from opt-in to opt-out label (#830)

- Router used "has worker-ok" (opt-in). It now uses "no manager label" (opt-out). Add a small helper (`for_workers`) and use it at every check, never a bare label test.
- **Lesson:** grep for every use of the old label first; several places (stop-when-gone, idle log, queued list) must flip together or a running card gets stopped.
- **Lesson:** one-off special cards (the P0 card) may still need the old explicit signal; keep it there and say so.
- **Lesson:** an action that used to "remove the label" (route-act unlabel) must now add the new one, or flagged cards route again at once.
- **Lesson:** do not reuse a short test variable name (`M`, `MG`): the test file already used it. grep before naming.
