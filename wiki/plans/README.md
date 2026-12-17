# Plans

Plans for scripts and features, written before building them.

## Rule: open plans have a Phases list (#1075)

A plan whose first line `Status:` starts with "planned" or "building" needs a `## Phases` heading followed by a numbered list (1. 1b. 2.), one item per worker card, or at least one prose line (a plan with no buildable steps; no worker card comes from it). The planner reads the list to file cards; a plan without the heading is invisible to it. Done, parked and superseded plans are exempt.

Check: `tools/check-plan-phases` (uses the planner's own `phases()` parser) lists misses as warnings (exit 0) until the plans-to-phases batches merge. Then switch CI to `--strict` (exit 1).
