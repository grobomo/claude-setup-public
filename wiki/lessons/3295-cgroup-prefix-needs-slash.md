# Lesson: to test "inside cgroup X", compare equal or prefix X plus a slash, never a bare prefix (#3295)
Topics: security testing

- A bare prefix match calls /system.slice/run-u7.servicex inside /system.slice/run-u7.service; the test "prefix" case in tests/test_check_runner_run_cgroup.sh guards this.
- Proof of where a sudo run lands must come from a system unit: from a login, pam_systemd reuses the login session, so the answer is wrong for the runner.
