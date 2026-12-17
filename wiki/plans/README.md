# Plans

Plans for scripts and features, written before building them.

## Rule: open plans have a Phases list (#1075)

A plan whose first line `Status:` starts with "planned" or "building" needs a `## Phases` heading followed by a numbered list (1. 2. 3.), one item per worker card. The planner reads that list to file cards; a plan without it is invisible to it. Done, parked and superseded plans are exempt.

Check: `tools/check-plan-phases` lists misses as warnings (exit 0) until the plans-to-phases batches merge. Then switch CI to `--strict` (exit 1).
