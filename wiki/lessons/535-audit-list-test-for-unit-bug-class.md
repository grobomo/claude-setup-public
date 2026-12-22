# Lesson: fix a bug class with a list test that fails on unlisted items (#535)

After two PATH bugs (#525, #531) a per-unit test (test 29) would only guard one unit. A shared test lists every `.service` as NEEDS (must carry the PATH line) or OK (audited, not needed). A new unit in neither list fails, so the next author must audit it. Audit by reading what the script runs: `command -v claude`, `shutil.which`, bare `gh`. A tool set by an env var (`GH=%h/.local/bin/gh`) or called by absolute path (`CLAUDE_BIN`) does not need PATH.

Check: `sh modules/monitoring/health-checks/tests/test_unit_path_audit.sh`; add a dummy `.service` and it must fail.

Update (#2174): the lists are gone. Each `.service` starts with `# path-audit: needs` or `# path-audit: ok REASON`; an unmarked unit fails. Per-unit markers avoid merge conflicts between unit PRs (decision 0178, as 0065).
