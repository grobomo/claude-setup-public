# Lesson: a flex row that fits by only a few pixels fails on another machine's fonts (#975)

At 375 px the Stop all row was chip 12em (184 px) + Stop all (~94) + P0 (~58) + gaps = ~352 px of 358. A different local font width pushed P0 to a second line, so the #641 check failed locally and passed in CI. Fix: chip basis 10em, about 30 px of slack.

Check: when a layout check passes on one machine only, add up the widths and look for a margin under ~10%. The browser check cannot run in the worker sandbox (#694), so this cause comes from the arithmetic, not a screenshot.
