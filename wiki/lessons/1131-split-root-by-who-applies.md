# Lesson: a "root installs this" regex must match who applies the file, not just the directory (#1131)

modules/vps-builder/ sat wholly in ROOT_RE, so roles that only the fleet deploy applies (to VPS hosts) got a gsu plan request that could never work. Split paths by the step that applies them (gsu here, fleet deploy there), one note per kind, and test each kind plus a mixed merge. A mutation that folds the two regexes back together proves the test.
