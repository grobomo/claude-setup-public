# Lesson: a new master-log part needs its rules file added to the level 3-4 allowlist in the rules test (#2910)
Topics: monitoring testing
<!-- Index: Lesson: a new master-log part updates the rules-test allowlist (#2910) -->

Adding `modules/pain/master-log-rules/guard.json` made `test_only_rules_set_level_3_4` in `modules/pain/tests/test_master_log_rules.py` fail: it lists the rules files allowed to raise a level to 3 or 4. That is on purpose (a stray rules file must not escalate silently), so a new part must add its name there in the same PR, plus a case in `test_each_part_level_and_action`.

Also: `git stash` does not hide an untracked new file, so "it fails on main too" after a stash can still be your own file. Use `git stash -u` or a clean worktree for that comparison.
