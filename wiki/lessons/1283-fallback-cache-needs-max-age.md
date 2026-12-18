# Lesson: a fallback cache needs a max age and a visible failure (#1283)
Topics: deploy-and-services shell-and-scripts

worker-alarm ran `gh pr list` with the caller's cwd. The services run in $HOME (not a git repo), so gh failed on every call, and the code silently returned the last good cache. Merged PRs stayed alarmed for hours. Two fixes: run the tool in a known cwd (the repo root, from the script path), and give the fallback a max age (3 x TTL) after which it raises its own alarm instead of serving old data.

Check: stub a gh that fails outside a git repo; run from another dir (tests/test_worker_alarm.sh C1-C3).
