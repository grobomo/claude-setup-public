# Lesson: a "blocked" label with no unblock trigger rots, and starves workers (#913)

The user saw idle workers while the Queued column stayed full. `tools/report-card-flow` showed why: worker cards are fast (median 1 h from created to Verify), but workers spent 37 % of the week in the router state `no-cards`. All 12 Queued cards were labelled blocked, and every blocker they named (#824, #830, #868, #653, #705, #710, #760) was already built and in Verify. Nothing moved a blocked card on when its blocker moved, so the queue looked full and nobody could take anything.

Two more traps the numbers showed:
- The daily idle score counted only `cap` and `start-fails`, so this kind of idle (no takeable card) never showed up anywhere.
- Raw board history is mostly noise: 3487 moves undone within 30 min in a week (Now <-> Queued flapping). Count first arrivals and "worked again after Verify", not every move.

Check: `tools/report-card-flow --days 7`; a high `no-cards` share means the manager owes worker cards, not that workers are slow.
