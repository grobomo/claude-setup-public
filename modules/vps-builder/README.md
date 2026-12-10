# vps-builder (work in progress: 6 components built and tested on vps2)

Secures a new server to the claude-setup standard with Ansible, one
role per component. Plan: wiki/plans/vps-builder.md. Decision: 0029.

Needs on the control machine (AlmaLinux AppStream packages):
`ansible-core` and `rhel-system-roles`. Target: python3.

    cp inventory.example.yml ~/.config/claude-setup/vps-inventory.yml
    ansible-playbook site.yml --check --diff   (dry run)
    ansible-playbook site.yml                  (apply)
    ansible-playbook site.yml --tags firewall  (one component)

Built and tested on vps2 (AlmaLinux 10.2, 2026-12-08): updates,
timezone, journald, auditd, firewall, selinux (to permissive). A
second full run changes nothing. Next: admin user, ssh keys, key-only login,
CIS baseline.

Optional: `vps_claude_pubkey_file` (private inventory) installs one
key for the claude account, `restrict` + `from=` the builder only
(no pty, no forwarding; man sshd). Tag `claude_key`. Used by the
essence tests (#68).

Optional: `vps_claude_ro_pubkey_file` adds `claude-ro`, a read-only
login for Claude: no password, no sudo (asserted), groups adm and
systemd-journal (read logs), key `restrict` + `from=` the builder.
Tag `claude_ro`. Skipped when the var is empty. Fleet plan (#68):
Claude keeps only this login; admin changes run from CI.
Limit: audit logs (/var/log/audit) stay root-only.

## Tests
`tests/test_vps_claude_ro_user.sh` plays the claude-ro role on
the container itself (root, throwaway container only; CI job
`vps-claude-ro-user`, AlmaLinux 10 + Debian 12): account,
groups, locked password, key line, drift repair (wheel,
sudoers file, extra key removed), and refusals.
Local run: `podman run --rm -v "$PWD:/vb:ro,Z" almalinux:10`
then install ansible-core and run the script.

## Fleet deploy from CI (#68, step b)
`.github/workflows/deploy-fleet.yml` runs site.yml from GitHub
Actions, so no admin key needs to live on the Claude server. Manual
start (inputs: tags, limit, apply; default is a dry run). The job
uses the "fleet" environment: a required reviewer approves each run,
admin bypass is off, and only `main` may deploy. All private values are
environment secrets: `FLEET_INVENTORY`, `FLEET_KNOWN_HOSTS`
(pinned; an unknown or changed host key fails the run),
`FLEET_SSH_KEY`, optional `FLEET_CLAUDE_RO_PUB`. The logic and input
allow-lists are in `run-fleet-deploy.sh`; test:
`sh tests/test_run_fleet_deploy.sh` (fake ansible, no network).
