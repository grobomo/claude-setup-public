# Lesson: back up a file to a fresh mktemp name, never a fixed /tmp name (#3471)
Topics: shell-and-scripts workers

A fixed /tmp/NAME may already exist (another user's). The backup cp failed, the restore cp then read that stranger's file and overwrote my tool. Use `mktemp`, or `git stash`/`git checkout`, and check each cp exit code. Recovery: `git checkout FILE`, reapply.

Also: a new helper call in a code path adds a line to fake-command logs, so old tests that count log lines by title must anchor on the command (`^add-local`).
