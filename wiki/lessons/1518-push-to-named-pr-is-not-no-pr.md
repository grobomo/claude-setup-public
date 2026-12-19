# Lesson: a router that counts "PRs" must know the card may name an existing PR (#1518)
Topics: workers testing

Card #1433 said "push to PR 1047's branch, no new PR". The worker did exactly that, but the router only looks for branches named for the worker and the card, so it logged "ended without a PR" twice. Repeated failures unlabel a card (MAX_FAILS), so a correct run could drop its card off the queue (#1312, #1420).

Fix: before counting a failure, `card_target_pr()` reads the card for "push to PR N" and `pushed_to_pr()` asks `gh pr view N` for a commit or merge after the run started. Only then is it a success (open: review row; merged: free the worker). Anything else keeps the old failure path, so a lookup error never hides a real failure.

Gotcha: compare against the run start time, not "has commits": the PR already had commits before the run.

Check: `bash tests/test_route_target_pr.sh` (T1-T4).
