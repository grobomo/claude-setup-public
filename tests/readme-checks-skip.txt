# README<TAB>reason. Listed READMEs are in tests/test_readmes_name_their_parts.sh (#2465).
keys/README.md	one data file (vps2.pub); the README states the NAME.pub rule for any key, not a list of parts
modules/claude/continuous-work/README.md	71 of 74 parts (units, hooks, timers) are not bullet heads; README is grouped by flow, a full list would be a rewrite of its own card
modules/claude/gsu-run/README.md	13 of 13 parts are not a bullet head (add-gsu-workers.sh, check-sudo-plan-fresh.sh, claude-sudo-window.sh, ...), so the LIST check would fail; README describes them in prose
modules/claude/lock/README.md	5 of 5 parts are not a bullet head (bashrc.d/, cl, claude-unattended, ...), so the LIST check would fail; README describes them in prose
modules/claude/research/README.md	4 of 5 parts are not a bullet head (install-research.sh, skills/, tests/, ...), so the LIST check would fail; README describes them in prose
modules/claude/role-agents/README.md	13 of 13 parts are not a bullet head (file-role-cards.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/role-agents/ux-walker/README.md	4 of 7 parts are not a bullet head (facts.py, flows.py, run-ux-walker-agent.py, ...), so the LIST check would fail; README describes them in prose
modules/claude/second-claude-user/README.md	1 of 3 parts are not a bullet head (tests/), so the LIST check would fail; README describes them in prose
modules/claude/subagent-models/README.md	3 of 4 parts are not a bullet head (scan-files.md, tests/, worker-rules.md), so the LIST check would fail; README describes them in prose
modules/claude/usage/README.md	not on the LIST yet; old unit names removed in #2540
modules/clock/README.md	checked by tests/test_clock_hub_readme.sh
modules/cloud-access/aws/README.md	5 of 5 parts are not a bullet head (cloud-access.conf.example, deny-policy.json, render-aws-cloud-access.sh, ...), so the LIST check would fail; README describes them in prose
modules/comms-app/README.md	checked by tests/test_comms_app_readme_parts.sh
modules/comms-app/tests/fonts/README.md	vendored font files; their names and hashes are pinned by SHA256SUMS, checked by ../test_local_ci_font.py
modules/essence-tests/tasks/README.md	its bullets name the runner scripts in ../, not the five task-N files here; each task file's format is read by check-task-result
modules/hub/README.md	checked by tests/test_clock_hub_readme.sh
modules/monitoring/README.md	checked by tests/test_monitoring_readme.sh
modules/README.md	checked by tests/test_modules_readme.sh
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
modules/briefing/units/README.md	no parts left: every unit was folded into the clock user job (#1728), the directory holds only this README
modules/vps-builder/roles/vps_admin_user/README.md	no test reads it (neither vps-builder test goes below roles/); two parts, defaults/ and tasks/, the usual Ansible role layout
