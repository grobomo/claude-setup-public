# RCA: A red PR on an assign-of-N card owned by another worker got no fix run
<!-- Index: RCA: A red PR on an assign-of-N card owned by another worker got no fix run || #4597 -->

## Symptom
A red PR on an assign-of-N card owned by another worker got no fix run during a P0: the assigned worker only fixed its own PRs and the owner was held

## Timeline
Under an open P0 a worker assigned to card N starts only card N or assign-of-N cards (decision 0315). A PR on an assign-of-N card made by another worker went red. The owner's fix run was held until the P0 ended (#555) and assign_fix (#4209) only took the assigned worker's own PRs. Nobody fixed the PR for the whole P0.

## Cause chain (5 whys)
1. The PR sat red. 2. The owner is held by the P0 rule. 3. The assigned worker is the only one allowed to run. 4. assign_fix filtered on the PR's worker == the assigned worker. 5. #4209 only covered PRs the assigned worker made itself.

## Why tests missed it
tests/test_route_assigned_red_pr_fix.sh had only own-PR cases and no P0 card.

## Why nobody noticed sooner (missing alarm?)
The held message looks normal (held until P0 ends). No alarm for a red PR held long under a P0.

## Fix
assign_fix also takes another worker's red, conflicting or sent-back PR on an assign-of-N card while a P0 is open: one fix run for the assigned worker on the PR's own branch, normal caps, route row moved to it. The P0 hold message names the takeover (#4597).

## Prevention
Tests T1-T5 in tests/test_route_assigned_red_pr_fix.sh; the mutation that turns the takeover off fails them.
