# Lesson: find a CI flake by comparing the job's first error line across recent failed runs (#1182)

- The runs API (`actions/runs?status=failure&created=>=T`) lists the PR numbers per run, so "another PR" needs no branch lookup.
- Key the match on job name plus first error line: the name alone also matches real, different failures.
- Gotcha: fork PRs have an empty `pull_requests` list; the tool skips those runs.
- Cap the runs inspected (each costs a jobs call and a log call).
