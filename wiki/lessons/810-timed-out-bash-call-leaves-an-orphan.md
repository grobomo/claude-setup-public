# Lesson: a timed-out Bash tool call leaves its command running, re-parented to a subreaper (#810)

Claude Code starts each Bash tool command in its own session. When the call times out, the command is not killed with it: the kernel re-parents it to the nearest subreaper, here the `systemd --user` of the account that started the route (not the worker's own), or pid 1. A killed route group does not reach it either (other session). Seen: a full-repo shellcheck held 400 MB for 33 min with swap full.

How to tell an orphan from a normal user process: look at the parent, not the session. A worker's own `systemd --user` legitimately runs dbus-broker, podman catatonit and user services for hours; those are never orphans. Only "parent is pid 1, or another account's user manager" is. Also skip `systemd`/`(sd-pam)` themselves: their parent is pid 1 too.

Gotcha 1: the parent rule alone is not enough. Podman double-forks its pause process (`catatonit -P`) and container monitor (`conmon`) on purpose, so they sit under the manager's user manager exactly like an orphan. The card assumed otherwise; a read-only `--dry-run` with `ORPHAN_MIN_AGE=0` on the real server showed every worker's pause process as a target before anything was killed. Dry-run against the real system before enabling any killer.

Gotcha 2: a rule test in a fake /proc needs every keep case in the tree (own manager, its children, the live route session, a young orphan, other users), or a too-wide rule still passes.

Check: `bash tests/test_reap_worker_orphans.sh`; `tools/reap-worker-orphans --dry-run` on the server lists only real orphans.
