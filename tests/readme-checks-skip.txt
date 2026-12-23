# README<TAB>reason. Listed READMEs are in tests/test_readmes_name_their_parts.sh (#2465).
keys/README.md	one data file (vps2.pub); the README states the NAME.pub rule for any key, not a list of parts
modules/backup/config-snapshot/README.md	8 of 8 parts are not a bullet head (install-config-snapshot.sh, restore-personal-configs.py, save-personal-configs.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/alarm-agent/README.md	4 of 4 parts are not a bullet head (alarm-agent.service, alarm-agent.timer, run-alarm-agent.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/audit-manager-day/README.md	4 of 4 parts are not a bullet head (audit-manager-day.service, audit-manager-day.timer, install-audit-manager-day.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/claude-user/README.md	8 of 8 parts are not a bullet head (claude-user-items.txt, copy-claude-files-to-user.sh, create-claude-user.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/continuous-work/README.md	71 of 74 parts (units, hooks, timers) are not bullet heads; README is grouped by flow, a full list would be a rewrite of its own card
modules/claude/daily-reflection/README.md	10 of 10 parts are not a bullet head (collect-issue-facts.py, install-daily-reflection.sh, label-issue-types.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/gsu-run/README.md	13 of 13 parts are not a bullet head (add-gsu-workers.sh, check-sudo-plan-fresh.sh, claude-sudo-window.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/hide-pr-attribution/README.md	2 of 2 parts are not a bullet head (install-hide-pr-attribution.sh, tests/), so the LIST check would fail; README describes them in prose
modules/claude/install/README.md	5 of 5 parts are not a bullet head (check-claude-code-daily.sh, install-claude-code.sh, install-claude-code-verify.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/lock/README.md	5 of 5 parts are not a bullet head (bashrc.d/, cl, claude-unattended, ...), so the LIST check would fail; README describes them in prose
modules/claude/major-digest/README.md	2 of 2 parts are not a bullet head (install-major-digest.sh, tests/), so the LIST check would fail; README describes them in prose
modules/claude/office-watchdog/README.md	2 of 2 parts are not a bullet head (check-office.py, tests/), so the LIST check would fail; README describes them in prose
modules/claude/research/README.md	4 of 5 parts are not a bullet head (install-research.sh, skills/, tests/, ...), so the LIST check would fail; README describes them in prose
modules/claude/role-agents/README.md	13 of 13 parts are not a bullet head (file-role-cards.py, finish-deploy-requests.service, finish-deploy-requests.timer, ...), so the LIST check would fail; README describes them in prose
modules/claude/role-agents/ux-walker/README.md	4 of 7 parts are not a bullet head (facts.py, flows.py, run-ux-walker-agent.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/second-claude-user/README.md	1 of 3 parts are not a bullet head (tests/), so the LIST check would fail; README describes them in prose
modules/claude/subagent-models/README.md	3 of 4 parts are not a bullet head (scan-files.md, tests/, worker-rules.md), so the LIST check would fail; README describes them in prose
modules/claude/usage/README.md	5 of 8 parts are not a bullet head (claude-usage-report.service, claude-usage-report.timer, install-claude-statusline.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/weekly-report/README.md	6 of 6 parts are not a bullet head (install-weekly-report.sh, run-weekly-report.py, tests/, ...), so the LIST check would fail; README describes them in prose
modules/clock/README.md	checked by tests/test_clock_hub_readme.sh
modules/cloud-access/aws/README.md	5 of 5 parts are not a bullet head (cloud-access.conf.example, deny-policy.json, render-aws-cloud-access.sh, ...), so the LIST check would fail; README describes them in prose
modules/comms-app/README.md	checked by tests/test_comms_app_readme_parts.sh
modules/comms-app/tests/fonts/README.md	vendored font files; their names and hashes are pinned by SHA256SUMS, checked by ../test_local_ci_font.py
modules/essence-tests/tasks/README.md	its bullets name the runner scripts in ../, not the five task-N files here; each task file's format is read by check-task-result
modules/hardening/firewall/README.md	2 of 2 parts are not a bullet head (manage-firewall.sh, tests/), so the LIST check would fail; README describes them in prose
modules/hardening/openscap/README.md	2 of 2 parts are not a bullet head (scan-cis-compliance.sh, tests/), so the LIST check would fail; README describes them in prose
modules/hardening/selinux/README.md	3 of 3 parts are not a bullet head (export-selinux-denials.sh, set-selinux-mode.sh, tests/), so the LIST check would fail; README describes them in prose
modules/hardening/ssh/README.md	6 of 6 parts are not a bullet head (docs/, enable-ssh-key-only-login.sh, .github/, ...), so the LIST check would fail; README describes them in prose
modules/hub/README.md	checked by tests/test_clock_hub_readme.sh
modules/monitoring/cleanups/README.md	5 of 5 parts are not a bullet head (cleanups-failed.service, cleanups.service, cleanups.timer, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/disk-monitor/README.md	12 of 14 parts are not a bullet head (add-journal-reader.sh, check-disk-usage.service, check-disk-usage.timer, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/health-checks/README.md	4 of 7 parts are not a bullet head (run-health-checks.service, run-health-checks.timer, tests/, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/heartbeat/README.md	8 of 10 parts are not a bullet head (check-app-from-other-host, check-manager-session.py, check-manager-session.service, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/leak-scan/README.md	3 of 3 parts are not a bullet head (install-leak-scan.sh, scan-all-repos-for-leaks.py, tests/), so the LIST check would fail; README describes them in prose
modules/monitoring/README.md	checked by tests/test_monitoring_readme.sh
modules/monitoring/repo-fingerprints/README.md	3 of 3 parts are not a bullet head (check-repo-fingerprints.py, install-repo-fingerprints.sh, tests/), so the LIST check would fail; README describes them in prose
modules/monitoring/review-rcas/README.md	1 of 3 parts are not a bullet head (tests/), so the LIST check would fail; README describes them in prose
modules/monitoring/scheduled-jobs/README.md	2 of 2 parts are not a bullet head (list-scheduled-jobs.py, tests/), so the LIST check would fail; README describes them in prose
modules/monitoring/security-checks/README.md	1 of 6 parts are not a bullet head (tests/), so the LIST check would fail; README describes them in prose
modules/monitoring/security-digest/README.md	4 of 4 parts are not a bullet head (install-security-digest.sh, post-security-digest.py, setup-audit-log-reader-group.sh, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/security-guard/README.md	15 of 15 parts are not a bullet head (activity-rules/, activity_scan.py, check-security-drift.py, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/ssh-login-alert/README.md	13 of 13 parts are not a bullet head (check-login-root-jobs.sh, copy-sshd-accepted.py, install-sshd-accepted-copy.sh, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/token-inventory/README.md	4 of 4 parts are not a bullet head (check-token-inventory.py, install-token-inventory.sh, make-token-audit-rules.py, ...), so the LIST check would fail; README describes them in prose
modules/monitoring/vpn-login-alert/README.md	4 of 4 parts are not a bullet head (install-vpn-login-alert.sh, post-vpn-logins.py, snapshot-wireguard-handshakes.sh, ...), so the LIST check would fail; README describes them in prose
modules/network/private-ca/README.md	8 of 8 parts are not a bullet head (install-intermediate.sh, make-intermediate-request.sh, make-phone-profile.py, ...), so the LIST check would fail; README describes them in prose
modules/network/wireguard/README.md	3 of 3 parts are not a bullet head (manage-wireguard-peers.sh, setup-wireguard-server.sh, tests/), so the LIST check would fail; README describes them in prose
modules/README.md	checked by tests/test_modules_readme.sh
modules/security/cloud-cert/README.md	4 of 5 parts are not a bullet head (check-cloud-cert-expiry.sh, cloud-cert-helper.py, install-cloud-leaf-cert.sh, ...), so the LIST check would fail; README describes them in prose
modules/security/totp/README.md	1 of 4 parts are not a bullet head (tests/), so the LIST check would fail; README describes them in prose
modules/system/maintenance/README.md	10 of 12 parts are not a bullet head (clean-own-tmp.service, clean-own-tmp.sh, clean-own-tmp.timer, ...), so the LIST check would fail; README describes them in prose
modules/system/updates/README.md	2 of 2 parts are not a bullet head (apply-system-updates.sh, tests/), so the LIST check would fail; README describes them in prose
modules/vps-builder/files/README.md	parts named by tests/test_vps_builder_sub_readmes.sh (loop over roles files group_vars); path is built from a variable, so "checked by" cannot match it
modules/vps-builder/group_vars/README.md	parts named by tests/test_vps_builder_sub_readmes.sh (loop over roles files group_vars); path is built from a variable, so "checked by" cannot match it
modules/vps-builder/README.md	parts named by tests/test_vps_builder_readme.sh (top entries and every role); path is built from a variable, so "checked by" cannot match it
modules/vps-builder/roles/README.md	parts named by tests/test_vps_builder_sub_readmes.sh (loop over roles files group_vars); path is built from a variable, so "checked by" cannot match it
modules/vps-builder/roles/vps_deploy_user/README.md	no test reads it (neither vps-builder test goes below roles/); two parts, defaults/ and tasks/, the usual Ansible role layout
README.md	repo front page: its bullets are goals (Repeatable, Safe, ...), and the 4800+ files are mapped by the module and tools READMEs instead
tests/ci-not-run.d/README.md	one reason file per test, names change with every PR; the folder is checked by tests/test_ci_runs_module_tests.sh
tests/harness/README.md	13 of 17 parts are not bullet heads (fixtures and scenarios/ are named in prose); only the fake tools are bulleted
tests/README.md	checked by tests/test_tests_readme.sh
tools/local-tests.d/README.md	540 conf files, one per test (decision 0065); the README gives the naming rule, a list would conflict on every PR
tools/README.md	checked by tests/test_tools_readme.sh
