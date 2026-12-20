# How to check that the VPS playbook is idempotent (#1274)
<!-- Index: VPS idempotence check || apply the playbook twice, fail on change (#1274) -->

Idempotent = running it again changes nothing. `modules/vps-builder/check-playbook-idempotent.sh PLAYBOOK` applies a playbook twice and fails if the first run fails or the second shows `changed` above 0 or `failed` above 0.

CI runs it on `modules/vps-builder/idempotence-check.yml` (roles that work in a plain container) in an almalinux:10 container. Add a role there once its test shows it needs no systemd, firewall or SELinux. Roles that need those are checked on a real server (`--check`).

Test: `sh modules/vps-builder/tests/test_check_playbook_idempotent.sh` (runs anywhere with ansible-core).

**Lesson:** parse the recap line (`changed=0 ... failed=0`) of the second run, not the exit code: a changing second run exits 0.
