# 0061 Run only the test-modules jobs a change needs (#256)
<!-- Index: 0061 Run only the test-modules jobs a change needs (#256) || accepted -->

Status: accepted (2026-12-14)

## Context
test-modules has about 40 jobs and runs every job on every push to any watched path. The Free plan runs 20 jobs at a time per account (GitHub docs, Actions limits: https://docs.github.com/en/actions/reference/limits). With several workers pushing, about 35 runs queued and PRs waited hours for green. PR 175's concurrency group cancels stale runs per branch; this record cuts the jobs per run.

## Options
1. Split test-modules into one workflow per module, each with its own `on.push.paths`. Many files; a skipped workflow posts no check at all, which breaks "all checks green" gates.
2. A third-party change-detection action (dorny/paths-filter, tj-actions/changed-files). tj-actions was compromised in March 2025 (CVE-2025-30066, secrets dumped into logs); community advice (r/devops, r/github, below) is pin by SHA or use plain `git diff`. A hand-kept filter list per job also rots.
3. A small in-repo tool (`tools/select-ci-jobs`) that reads the workflow itself: each job's paths are the module, tests and tools it names (plus those its test files name). A `changes` job runs it; every other job has `needs: changes` and an `if:`.

## Choice
Option 3.

## Why
- No new dependency; plain `git diff` (rule 6).
- No list to keep in sync: a new job is covered by the paths it already names.
- Fails open: an unclaimed file, a change to the workflow or the tool, any error, or a failed `changes` job runs every job. A wrongly skipped job looks green, so doubt means "run".
- Update (#1333, the record above stays as accepted): a push to `main` now runs only the jobs for `HEAD^..HEAD` (first parent), because the merge train merges a PR only after its up-to-date head passed, so a full run repeats jobs that just passed. `tools/ci-pick-jobs` does the choice; `schedule` (daily, 09:00 UTC = 03:00 CST) and `workflow_dispatch` run everything. Doubt (no parent, empty diff) still runs all.
- Update (#1333, manager): runs on `main` are no longer cancelled by a newer push (`cancel-in-progress` only off main). Each main run now tests only its own commit, so a cancelled run would leave that commit's jobs untested until the nightly run.
- Before #1333: `main` and manual runs always ran everything.
- Skipped jobs still count as passing for `tools/self-merge-pr` ("skipping" is an OK bucket) and route-prs only treats FAILURE/CANCELLED/TIMED_OUT as red.

## Community opinion (not official docs)
- r/devops, tj-actions compromise thread: pin actions by full SHA; review bot bumps. https://reddit.com/r/devops/comments/1jbzdsm/tjactionschangedfiles_gh_action_is_compromised/
- r/github, "list of modified files in github action": the tj-actions advice "didn't age well"; plain git with fetch-depth works. https://reddit.com/r/github/comments/1c6qqc7/how_can_i_get_a_list_of_modified_files_in_github/

## Check
`bash tests/test_select_ci_jobs.sh`, `bash tests/test_ci_pick_jobs.sh`; in CI, the `changes` job log prints the chosen jobs.
