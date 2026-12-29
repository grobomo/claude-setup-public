# Lesson: when the host has no free inodes, run-mutation cannot copy the tree (#4070)
Topics: testing workers

On 2026-12-29 `tools/run-mutation` died with "No space left on device" while `df -h` showed 7 GB free: the root filesystem had only about 2.6k free inodes (`df -i`), and run-mutation copies the whole tree into /tmp. Check: `df -i /tmp` before blaming bytes. Workaround that keeps the real tree safe: copy only the script and its one test into a new `mktemp -d`, apply the mutation with sed there, run the test, delete the copy. Say so in the PR.
