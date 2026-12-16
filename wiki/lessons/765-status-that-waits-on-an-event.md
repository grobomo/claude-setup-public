# Lesson: a status that says "changes when X happens" needs code at X (#765)

Date: 2026-12-16. Source: card #765; decisions 0066, 0067, 0076, 0078 and 0079 were merged but still said "proposed ... manager accepts on merge".

**Lesson:** text like "accepted on merge" is a promise that some step will edit the file later. If no tool runs at that event, the promise is silently broken and the wiki lies. When you write such a status, make the event's tool do the edit (here: the merge sweep and hand-merge-pr call `tools/accept-merged-decisions`), and add a check that finds the misses (health check `decisions-accepted`). Write the fix at the event so it happens without anyone remembering; write the check so a miss becomes a card.

Also: a lint for "merged but still proposed" must run on main, not in PR tests: in a PR the new record is still honestly proposed.

Check: `tools/accept-merged-decisions --check` on main prints "no merged ... record left proposed".
