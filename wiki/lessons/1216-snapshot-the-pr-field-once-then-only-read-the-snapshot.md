# Lesson: snapshot a PR-body field the first time you see it, and read only the snapshot afterwards (#1216)

A PR body can be edited after merge, so "After deploy:" lines are saved to the state folder the first time run-after-deploy sees the PR, even when the field is empty (so adding it later does nothing). Honest limit: the snapshot is taken at the first deploy run, not at the merge itself.

Check: tests/test_run_after_deploy.sh "edited body ignored: snapshot still runs, nothing removed".
