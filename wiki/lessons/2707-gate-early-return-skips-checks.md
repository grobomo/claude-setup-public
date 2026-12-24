# Lesson: an early return on "no trigger" must not skip checks that need no trigger (#2707)
Topics: security shell-and-scripts

A gate that returned [] when no trigger word matched also skipped the Evidence entry checks, so a bad entry passed. Split the cheap checks (entries exist) from the trigger-only rules (needs evidence, model hook). Test: no trigger plus a missing file must be refused.
