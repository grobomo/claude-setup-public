# Lesson: passes on the host but fails in one CI job: compare that job's installed packages (#1447)
Topics: testing

PR 1160's test imported the python3 markdown module. It passed on the host and in the wiki-viewer job, and failed in the other jobs: only the wiki-viewer job installs markdown (.github/workflows/test-modules.yml). Each CI job is its own fresh machine with its own package list.

Check: every module a test imports is installed by each job that runs the test, or the test skips with a clear line when it is missing.
