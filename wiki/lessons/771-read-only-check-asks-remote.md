# Lesson: a read-only check on an unpulled tree must ask the remote, and gh needs a git cwd (#771)

accept-merged-decisions --check looked only at the local tree. On a tree that had not pulled the merge, it raised a false alarm ("record still says accepts on merge"). Fix: ask the remote (gh) whether the PR merged before advising. Then under systemd the check failed again: gh finds its repo from the current directory, and the unit's cwd is not a repo. Fix: run gh inside the decisions folder (a git cwd).

Check: run `--check` from `/` and from a stale clone; neither may give a false alarm. Any script run by a timer should not rely on the cwd: cd into the repo, or pass `-R OWNER/REPO` to gh.
