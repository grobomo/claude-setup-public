# Lesson: a mutation test must back up to a private mktemp or repo-local file, never a fixed /tmp name (#4000)
Topics: testing

A fixed /tmp/NAME backup can already exist (another user's file), so `cp` fails silently and the later restore copies a stranger's file over your work. Use `mktemp` (or a file in the clone), check the copy worked, and never leave a background job that restores later.
