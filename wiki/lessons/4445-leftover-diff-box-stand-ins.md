# Lesson: a whole-host leftover diff of step 10 and the Uninstall finds more than the Stays line names (#4445)
Topics: testing security
<!-- Index: Lesson 4445: step 10 leftover diff in a systemd box || stand-ins and what the diff showed -->

On 2026-12-30 tests/test_quickstart_step10_leftovers.sh ran the set-up guide's 5b and 5d boxes and the quickstart Uninstall boxes as a wheel login in a rootless podman systemd box, with a snapshot before and after (tools/snapshot-host-state).

- A rootless box has no working logind, so `sudo loginctl disable-linger` fails there. A stand-in `/usr/bin/loginctl` must be written AFTER the 5d run: 5d updates systemd and puts the real binary back. It must be in `/usr/bin`: sudo's `secure_path` has no `/usr/local`.
- One run takes about 5 minutes (mostly 5d); run it once per change, not in a loop.
- The diff after the Uninstall named nothing outside the step 10 hardening (firewalld and its packages, the ssh drop-ins and rollback job, journald drop-in), the `dnf-plugins-core` package and the account-file backups, except one leftover the Stays line does not name: the empty `~/.config` folder. Its keep line says so until a fix lands.
- To prove the test catches a leftover, run it with `QS_MD=COPY` where COPY is the quickstart without the `sudo userdel -r` box: it prints `FAIL leftover: user claude`.
