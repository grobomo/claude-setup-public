# Lesson: git stores the exec bit; a script added as 100644 deploys as "Permission denied" (#526)

Three health checks (disk-memory, cpu-load, vpn-snapshot) were committed with mode 100644. The tests passed because they build their own fake checks with chmod 755; only the deployed runner, which runs the real files, got "cannot start: Permission denied", and a P1 card opened. Fix: `git update-index --chmod=+x FILE` (sets the mode in the index even when the file system does not), plus a test that reads `git ls-files -s` and wants 100755 for every SCRIPT the manifest names. Pattern: when tests use fixtures, add one test that checks the real config against the real repo.

Check: `git ls-files -s DIR | grep -v 100755` lists any script that will not run.
