# Lesson: check mode never makes the users it plans (#319)

A dry run (`ansible-playbook --check`) of the remote-workers role failed on VPS2: "dict object has no attribute claude5". Check mode only reports that it would add user claude5, so the later `getent passwd` lookup has no UID for it, and every task that builds a path from that UID crashes.

Fix: guard those tasks with `when: not ansible_check_mode or item in getent_passwd`. A dry run skips them for users that do not exist yet, while a real run still fails loudly if a user is missing.

Gotcha: the role test only did real runs, so it never saw this. Any role that makes accounts needs a check-mode run on a fresh host as a test (here: check 1c).

Check: tests/test_vps_remote_workers.sh check 1c fails without the guard and passes with it (run in an almalinux:10 container).
