# Lesson: map a repo-wide lint to the whole directory, not to the files it was written for (#1790)
Topics: testing workers

The gh-needs-repo lint (#1658) ran only for three files, so a new bare gh call in another tool (check-wiki-numbers, #1531) passed its own PR and turned main red later. One line `tools/` in local-tests.d runs it for any tools/ change (prefix match).

Check: drop -R from a gh call in any tool; tools/run-local-tests --list that file must list tests/test_route_pr_files_repo.sh.
