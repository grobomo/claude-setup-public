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
