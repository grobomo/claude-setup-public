# Lesson: a leftover check diffs the whole host, not only the items the guide names (#4373)
Topics: testing

The Uninstall check only looked at the key lines it knew. A before/after snapshot (tools/snapshot-host-state piped into the container with `podman exec -i C bash -s snap`) plus a keep file shows the rest: step 6 leaves root's .ssh folder, and the Uninstall text does not remove the step 7b login. Each such finding is a comment in tools/quickstart-ssh-keep.txt, so nothing new can slip in unseen.
