# Lesson: an installed copy needs a sync hook at deploy (#888)

record-claude-status.py is copied into each worker's ~/.local/bin by setup-worker-account. A merge changed the source, but the copies only updated when someone re-ran setup by hand, so 4 workers ran the old file for about 11 hours (#884).

Rule: any file that is COPIED (not run from the repo) needs a step in the deploy that re-copies it when the source changes. Read the list of sources from the one script that does the copy (`setup-worker-account --list-sources`), never keep a second list: a second list drifts the same way the copies did.

Check: change one source file in a test repo and see every worker re-synced; change an unrelated file and see none. Then mutate the "is it a source file" test and see the test fail.
