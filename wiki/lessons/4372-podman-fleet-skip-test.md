# Lesson: a dry-run test on a non-root host needs a rootless container and a positive check for each skip (#4372)
Topics: testing

The part 5 dry run test used to say "ok (skipped)" everywhere except the root CI job, so a change that stopped a fleet role from skipping went unseen. It now re-runs itself in a rootless almalinux:10 podman container (about 100 s, ansible-core installed with dnf) and, besides failed=0, needs "skipping" under the vps_remote_workers and vps_monitoring tasks. The FAIL line starts with the failing role name, because the test runner cuts long lines. Mutation: dropping the when: block of the monitoring include task fails the test with "FAIL vps_monitoring: 5c dry run".
