# shellcheck shell=bash
# One systemd podman box at a time (#4473). Source it just before
# `podman run`. CI runs suites 4 at a time (RUN_LOCAL_TESTS_JOBS=4); three
# privileged systemd boxes plus their dnf installs at once on a 4-vCPU
# runner fail at the guide's 5b box (3 of 3 tests red, and red by hand with
# the three run together; each passes alone). The lock is a fixed path
# outside the suite's TMPDIR, so every box test sees the same file; it is
# released when the test exits.
exec 9>"${SYSTEMD_BOX_LOCK:-/tmp/claude-setup-systemd-box.lock}"
flock 9
