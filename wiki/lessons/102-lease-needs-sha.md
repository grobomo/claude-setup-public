# Lesson: give --force-with-lease the sha (#102)

**Lesson:** after rebasing a branch that was never fetched as a remote-tracking ref, `git push --force-with-lease` refused with "stale info": with no `origin/BRANCH` it has nothing to compare. Read the remote head, then lease on it explicitly:

    B=BRANCH
    git ls-remote origin $B
    L=--force-with-lease=$B:SHA
    git push origin $B "$L"

Check: `git ls-remote origin $B` shows the new head. Never fall back to plain `--force`: the lease is what stops you overwriting a worker's push.
