# Lesson: test a hand-kept allowlist against the source it mirrors, so a new entry cannot be forgotten (#1569)
Topics: deploy-and-services shell-and-scripts

deploy-main's NOROOT_RE lists vps-builder files that only CI runs. #1274 added two CI scripts and nobody updated the list, so deploy-main told the user "root installs these". The fix adds them, and a test reads every vps-builder file the workflows name and fails if one would be flagged. The next CI script fails the test instead of reaching the user.

Gotcha: when mutating a file by line number (`sed -i '96s/...'`), an earlier edit can shift the line, and the mutation silently changes nothing ("mutant survived"). Address by pattern (`/^NOROOT_RE=/s/...`) instead.
- Named in CI is not the same as CI-only (#1574): a file CI lints may also be root-installed. Such a file goes in the test's ROOT_ALSO_IN_CI list, never in NOROOT_RE, which would hide a real root install.
