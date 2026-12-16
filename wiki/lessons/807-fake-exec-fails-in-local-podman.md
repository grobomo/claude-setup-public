# Lesson: a container test that execs a fake tool cannot pass in this host's rootless podman; let one broken guard not cascade, and let CI judge that check (#807)

Story: the #807 test puts a fake `systemctl` (a `#!/bin/sh` script in a temp folder) first in PATH, like the switch-script tests. Locally, in `almalinux:10` under rootless podman, every freshly written script failed with "cannot execute: required file not found", whatever the shebang (/bin/sh, /usr/bin/sh, /bin/bash, /usr/bin/bash), in /tmp, /root, a `--tmpfs /tmp:exec` or a host bind mount. The existing `test_switch_claude_user.sh` fails the same way here (4 of 7). This is the open exec puzzle of lesson 694, not a test bug.

Second finding: the guard that failed to fire (unit active) was tested with `apply`, so the script went on and deleted the fixture, and two later, unrelated checks failed too. Refusals are checked before the mode matters, so those tests now use `check`: a broken guard costs one FAIL line, not three.

**Lesson:** when a fake tool cannot run locally, say which single check CI must judge (PR body), and write refusal tests in the non-destructive mode so one failure stays one failure.

Check: `sh modules/claude/claude-user/tests/test_remove_admin_claude_copies.sh` in an almalinux:10 container here prints `passed 12, failed 1` (only test 5); CI (Docker) must show 13/13.
