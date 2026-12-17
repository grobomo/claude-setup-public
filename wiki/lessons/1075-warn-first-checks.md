# Lesson: roll a new wiki check out as a warning first, then flip it to strict (#1075)

When many existing files would fail a new rule, ship the check with a default warn mode (exit 0, lists misses) and a `--strict` flag. Flip CI to strict once the backlog is fixed. Test both modes, and test that exempt files (done, parked) are never listed.
