# Lesson: a scan test needs a committed mutation case, not a by-hand claim in the PR body (#4034)
Topics: testing

A test that scans real files passes while the scan is broken. Feed it a temp dir with one bad and one good input through an env override (RP_CONF_DIR) and assert exit 1 and exit 0. Guard the self-call with the same override so it does not recurse.
