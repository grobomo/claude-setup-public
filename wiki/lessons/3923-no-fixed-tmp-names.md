# Lesson: never back up to a fixed /tmp name; another user's old file there can be copied back over your work (#3923)
Topics: testing shell-and-scripts

During a mutation test I ran `cp FILE /tmp/s.bak && mutate; cp /tmp/s.bak FILE`. The first cp failed (permission denied: another user already owned /tmp/s.bak), so the mutation did not run, but the restore after `;` still ran and copied that stranger's old file over mine. `git diff --stat` showed 200 unexpected lines.

- Restore from git instead (`git checkout FILE`), or use `mktemp` inside the clone.
- Check `git diff --stat` after any mutation test, before committing.
