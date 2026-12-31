# Lesson: a rootless-podman box with systemd runs the guide's whole 5c dry run, so no role needs a test-only skip (#4415)
Topics: testing wiki-and-docs

The plain-container test (#4221) must skip the roles that need systemd. A privileged box from the pinned AlmaLinux 10 init image (`/usr/sbin/init` as PID 1) runs the guide's 5b and 5c lines as a wheel login with no extra tags, and `PLAY RECAP` shows `failed=0` in about a minute. Two traps: the box needs what a cloud image has (sudo, libselinux-utils, openssh-server, an authorized_keys file), and it needs `modules/hardening` next to `modules/vps-builder`, because roles reach `../hardening` (the guide's 5a tarball has the whole tree).

Check: `bash tests/test_set_up_new_vps_dry_run_all.sh`; dropping `and not ansible_check_mode` in `vps_ssh_root_off` makes it fail (`tools/run-mutation`).
