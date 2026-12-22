# Lesson: a gitleaks history scan with no --log-opts reads every fetched branch, so one branch with a flagged string turns main and every PR red (#1728)
Topics: security testing

On 2026-12-21 main's "leaks / scan" went from success (05:15 UTC) to failure (05:19 UTC) on a commit that only added an ADR. Every open PR's leak check failed the same way: the dir scan said "no leaks found", the history scan said "leaks found: 1". The cause was a fake 18-character ping key in a test on one worker's PR branch, pushed about 05:17 UTC.

Why: gitleaks v8.30.1 `sources/git.go` runs `git log -p -U0 --full-history --all --diff-filter=tuxdb` when no `--log-opts` is given. With `actions/checkout` and `fetch-depth: 0`, all pushed branches are present, so `--all` scans them all. The output was `--redact` with no `-v`, so only the count showed and the wrong commit looked guilty.

What to do: scope the PR/push history scan to the checked-out ref (with `--log-opts`, gitleaks adds none of its defaults, so pass them yourself; it splits the value on spaces, gitleaks issue 1153). Keep an all-branches scan in a scheduled job that raises a finding without failing PR checks. In tests, use an obviously fake low-entropy value for keys.

Check: `grep -n 'log-opts' .github/workflows/scan-for-leaks.yml` shows a ref (for example `HEAD`); when one PR's leak check fails, compare it with main's last runs before blaming the PR.

Source: https://github.com/gitleaks/gitleaks/blob/v8.30.1/sources/git.go
