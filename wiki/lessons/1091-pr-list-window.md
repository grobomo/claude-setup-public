# Lesson: a "newest 100" PR list loses long-lived open PRs, so also ask for --state open (#1091)

`gh pr list --state all -L 100` only sees the newest 100 PRs. An open PR
about 170 PRs old fell out of it, so route-prs printed [] and the router
counted a failure for a card that had a PR (#844). Open PRs never age out
of `--state open`: query it as well and merge by PR number. Merged and
closed PRs are only needed since the run started, so the window is fine
for them. Any "-L N" list used to find one known thing needs this check.
