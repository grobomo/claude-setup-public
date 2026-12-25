# Lesson: a how-to names the files that exist on main today, not the names a pending rename will give them (#2856)
Topics: wiki

The review of #2508 asked to rename pod-beat, pod-peers and check-pod-peers to group-* in wiki/howto/set-up-watch-group.md and to revert the path fixes in modules/deadman and tests/deadman. On main the files are still modules/deadman/pod-beat, pod-peers.example and check-pod-peers, and tests/deadman/test_pod_beat_units.sh reads the how-to by its new path. Doing either would give commands that fail (`cp group-peers.example` finds nothing) or a test that reads a missing file. Check with `ls modules/deadman` before renaming names in a doc: rename the doc in the same change as the code, or after it.
