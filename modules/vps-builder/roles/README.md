<!-- Index: vps-builder roles README || every role and the order they run in (#2460) -->
# vps-builder roles

One folder per component. `site.yml` runs them top to bottom, so order matters (ssh root login is closed only after the other access roles ran). Each role has `tasks/main.yml` and usually `defaults/main.yml` (the settings you can override per host).

## Order in the main play

1. `vps_updates`: all package updates; reboots only if needed (`needs-restarting -r`; when it is not installed yet the check is skipped with a notice). On a local connection (Claude on the VPS itself) it never reboots: it prints "reboot by hand" instead (#4253).
2. `vps_deploy_user`: the deploy account, key limited to the builder address.
3. `vps_admin_user`: the admin account (refuses without a name).
4. `vps_claude_ro_user`: read-only account for Claude; skipped without a key.
5. `vps_remote_workers`: accounts for remote workers; skipped without key and list.
6. `vps_monitoring`: monitoring; skipped unless repo, issue and user are set.
7. `vps_ssh_root_off`: turns off ssh root login (refuses if connected as root).
8. `vps_timezone`: sets the time zone.
9. `vps_journald`: persistent journal.
10. `vps_auditd`: audit rules watching the files that matter.
11. `vps_firewall`: firewall on, ssh allowed first.
12. `vps_selinux`: moves SELinux from disabled to permissive, with relabel. On a local connection it does not reboot for the relabel: it prints "reboot by hand" (#4299).
13. `vps_cis_baseline`: OpenSCAP scan with the CIS rule lists in its `files/`. An oscap error (exit code other than 0 or 2) stops the play instead of counting as 0 failing rules (#4365).
14. `vps_claude_code`: Claude Code from its signed dnf repo.
15. `vps_ssh_key_only`: turns ssh password login off through the tested hardening script, with its trial (#4254). Last on purpose: keys must work first. While the trial has seen no key login yet, the run reports changed and says to log in again with the key before the trial ends (#4269).

A dry run (`--check`) on a fresh VPS passes: `vps_firewall` and `vps_auditd` skip their system role when firewalld or auditd is not installed yet, `vps_cis_baseline` skips the scan without oscap, and `vps_claude_code` skips the install while its repo file is missing, each printing a "would ..." line (#4366, #4365, #4267); `vps_ssh_root_off` skips the rollback-timer stop (#4266).

## Log forwarding (only hosts in these groups)

- `vps_log_receiver`: the log host; takes logs over TLS and prunes received console-runner logs older than `vps_log_retention_days` (default 30, the consent's retention, #3825).
- `vps_log_sender`: forwards logs to the log host over TLS.
- `vps_log_cert`: shared helper; issues the host cert from the fleet log CA. Used by the two roles above, not listed in `site.yml` itself.
