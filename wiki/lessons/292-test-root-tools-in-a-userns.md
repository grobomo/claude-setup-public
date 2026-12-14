# Lesson: a "needs root" shell tool can be tested offline in a user namespace (#292)

The gsu tool refuses to run unless uid is 0, and its real test needs a CI VM. `unshare -Urm` makes you "root" in a private namespace, with a private mount table: `cp -r /etc` + `mount --bind` gives a private /etc, `mount -t tmpfs` a private /var/log. Only one uid exists there, so stub `runuser`, `chgrp`, `chown`, `setfacl` (PATH stubs that log their arguments) and add fake users to the copied /etc/passwd. This gives a fast local test of logic (locks, account checks, used-plans) and mutations. Mode and ACL checks still need the real CI test.

Gotchas: pick user names that do not exist on the host (getent finds the host's entry first); never `pkill -f` a pattern that matches your own shell's command line.

Check: `bash modules/claude/sudo-window/tests/test_gsu_per_worker.sh` passes with no root, and fails on each mutation in the PR body.
