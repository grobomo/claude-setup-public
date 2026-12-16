# Lesson: a queue step that needs private names calls a fixed script that reads a root-owned config (#603)

The approval queue's steps file is in a public git repo, so a step cannot carry real account names. Better than a hand-made root file (it costs the user an extra manual step and a wasted approval): let the fixed script derive the names from data root already trusts (an existing root conf, accounts matching a naming pattern). Keep an optional root-owned `/etc/NAME.conf` as an override. The script takes no arguments, checks the file is root-owned and not group/other writable, validates every name (regex and "exists, not uid 0"), and refuses on any unknown line, so the caller chooses nothing.

Gotchas: `gsu` install records `SUDO_USER` as the human account, so the wrapper must pass the one already in the gsu conf, or it would overwrite it with the wrong user. A user namespace has one uid, so "file owned by another user" cannot be tested there. The first mutation run missed the name-regex check because `id -u` already failed on the bad name: add an account that exists but is badly spelled (`Odd`).

Check: `bash modules/claude/sudo-window/tests/test_add_gsu_workers.sh` passes, and each mutation in the PR body makes it fail.

Second gotcha: a test that copies the host's `/etc` inherits the host's real accounts (names doubled in the output). Give the test its own `/etc/passwd`.
