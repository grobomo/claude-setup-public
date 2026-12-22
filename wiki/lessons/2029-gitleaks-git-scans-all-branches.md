# Lesson: gitleaks git with no --log-opts scans every fetched branch (#2029)
Topics: security testing

With `fetch-depth: 0`, a bare `gitleaks git` runs `git log -p --full-history --all`, so one bad branch turns main red. Pass `--log-opts="--full-history --diff-filter=tuxdb HEAD"` (setting log-opts drops gitleaks' defaults, so repeat them). Keep all-branches coverage in the daily scan (modules/monitoring/leak-scan). Test: tests/test_leak_scan_head_only.sh.
