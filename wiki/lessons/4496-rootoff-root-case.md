# Lesson: a refusal message should name the setting to change, and a test should run the refused case (#4496)
Topics: testing
<!-- Index: Lesson 4496: root-connected refusal test || name the setting, test the refusal -->

The vps_ssh_root_off assert had no test: removing it passed. The new case runs with ansible_user=root and needs failed=1, both names in the message and no drop-in file; with the assert replaced by `that: true` it fails (run-mutation: CAUGHT).

Check: `ANSIBLE_PLAYBOOK=path/to/ansible-playbook bash modules/vps-builder/tests/test_vps_ssh_root_off.sh` (skips without ansible; a pip venv of ansible-core is enough).
