# Lesson: changing one render call breaks text checks that pin its exact shape (#646)

The comms app has no node, so many tests grep the served JS for the exact call text. Dropping `pin||` from `row(i,L,pin||nw)` broke PN8, NW2, SR4 and AT1 at once, though only PN8 was about pins.

Check: after changing a JS line, grep the tests for its old text (`grep -c "old text" tests/*.sh`) and update every hit in the same commit. Add a negative check (`!=`) for the old text so a revert fails.
