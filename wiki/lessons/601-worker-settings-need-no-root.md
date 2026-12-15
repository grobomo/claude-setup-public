# Lesson: worker settings need no root step (#601)

A worker's own ~/.claude/settings.json is owned by the worker, so any installer that edits it runs as that worker through tools/as-worker (as setup-worker-account step 7 does with install-hide-pr-attribution.sh). The #538 part 2 plan wrongly asked for a gsu (root) run. Root is only for things outside the worker's home (account, sudoers, linger).

Check: `tools/setup-worker-account --check claude3` prints "OK   PR attribution hidden".
