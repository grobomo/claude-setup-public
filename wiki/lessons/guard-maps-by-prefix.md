# Lesson: map a repo-wide guard by folder, not by file list

On 2026-12-17 PR 898 added `tools/finish-deploy-requests` with `secretary say "#N"` (a bare issue number, refused since #766). Its CI stayed green: the guard test `tests/test_say_full_form.sh` was mapped in `tools/local-tests.d/` to five named tools files, so a new tool never ran it. The next PR that touched `modules/` (896) failed on code it did not change.

- A test that scans a whole folder for a pattern gets a folder prefix (`tools/`) in its `.conf`, never a list of today's files.
- A CI failure in a file the PR did not touch means main is broken: fix main first, then rerun the PR. No send-back.
