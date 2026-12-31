# Lesson: to make a rerun idempotent when a fix cannot repair every rule, record what the last fix left failing (#4503)
Topics: deploy-and-services
<!-- Index: Lesson: CIS kept list makes the rerun changed=0 (#4503) -->

- A "fix when count > 0" task never settles if some rules stay failing after the fix: every dry run says changed, every real run fixes again.
- A changed_when edit alone cannot tell a rule the fix can still repair from one it already failed on. The role writes the titles still failing after a real fix, plus the sha256 of the data stream, to a root-only file in vps_cis_log_dir; later runs skip the fix when every failing rule is on that list and the hash matches.
- A new failing rule, or a new data stream, is not on the list, so the fix runs again.
- Test with a stub oscap that keeps N rules failing and logs each --remediate call; tests/test_vps_cis_baseline_scan.sh skips without ansible-playbook, so run it with ANSIBLE_PLAYBOOK and RUN_LOCAL_TESTS_SANDBOX=1 to see the PASS lines.
