# Lesson: work that runs after a PR merges needs its own state file, because per-open-PR state is pruned the moment the PR closes (#949)

The merge sweep keeps `merge-sweep.json`, but each run drops every key whose PR is no longer open. A "once per PR" guard for the follow-up card stored there would vanish right after the merge, so a repeated merge report would open a second card. The fix was a separate list, `review-followups.json`, capped at the last 500 PRs.

The second point: a merged PR is never listed again, so an after-merge step gets exactly one try. A failure must leave a trace someone acts on (log line plus a secretary alert), not a silent "retry next tick" that never comes.

Check: for any new after-merge step, ask "where does the done-marker live, and is it pruned with open PRs?" and "what happens if this one call fails?"
