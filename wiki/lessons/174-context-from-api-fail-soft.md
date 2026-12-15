# Lesson: the live tree is not a git checkout, so get repo context from the API and fail soft (#174)

L2 triage runs where the code is deployed, and that tree has no .git, so `git log` cannot give recent commits. The list comes from `gh api repos/R/commits` instead. Context that only helps (not required) must never block the main job: any API, JSON or repo-name failure is logged as a non-model event and triage goes on with `(none)`. Also: when a call is added, tests that looked at the "last N log lines" shift; match the specific line, not its position.

Check: `bash modules/l1-support/tests/test_triage_issue_with_l1.sh` gives "failed 0", including the API-failure case (C3).
