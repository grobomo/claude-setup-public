# Lesson: back up a file for a mutation test in your own mktemp dir (#415)

I saved the tool to /tmp/r.bak before mutating it. The cp failed (a file of that name already existed, owned by someone else), and the later "restore" cp copied THAT file over my tool. I had to redo the edit. Use `B=$(mktemp -d)/b` (unique, yours), or `git stash`/commit before mutating.

Check: after restoring, run the tests and `git diff --stat` before going on.
