# Lesson: every gh call outside a clone needs -R, and a missing repo must fail closed (#1640)
Topics: workers shell-and-scripts

<!-- Index: gh needs -R outside a clone (#1640) || hand-merge-pr batch refusals -->

- `gh pr view N` takes the repo from the cwd. The merge sweep runs in $HOME, so it failed: "not a git repository". Every merge in a batch was refused.
- Fix: resolve the repo once (PR_REPO, else PUBLIC_REPO), refuse if none, and pass it to every gh call. Never fall back to the cwd.
- Test: make the fake gh fail without `-R` and run the tool from a non-git cwd. Then dropping -R at any one call site fails a test.
- Gotcha: a repo in the env changes how helpers (steps-to-pending) call gh (`api --paginate`); the fake gh in older tests must serve that form too.
- Update 2026-12-26 (#3236): the #1640 fix covered the sweep's own gh calls, not the tool it starts; rerun-network-flakes ran gh repo view outside a git folder and failed 826 times from 2026-12-19; the sweep now sets CI_REPO for it. Pass the repo to child tools too.
