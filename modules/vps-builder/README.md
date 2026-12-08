# vps-builder (WORK IN PROGRESS, not yet run on a server)

Secures a new server to the claude-setup standard with Ansible, one
role per component. Plan: wiki/plans/vps-builder.md. Decision: 0029.

Needs on the control machine (AlmaLinux AppStream packages):
`ansible-core` and `rhel-system-roles`. Target: python3.

    cp inventory.example.yml ~/.config/claude-setup/vps-inventory.yml
    ansible-playbook site.yml --check --diff   (dry run)
    ansible-playbook site.yml                  (apply)
    ansible-playbook site.yml --tags firewall  (one component)

Components so far: updates, timezone, journald, auditd, firewall,
selinux (to permissive). Next: admin user, ssh keys, key-only login,
CIS baseline.
