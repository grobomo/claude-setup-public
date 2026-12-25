# Lesson: after a rename, a path-exists check over the how-tos finds the stale names (#2875)
Topics: deploy-and-services

After the #2850 rename the how-tos still named pod-* files that no longer exist. A small test (tests/deadman/test_group_howto_names.sh) now checks that every modules/, tests/ and wiki/ path a how-to names exists, and that no old POD_ name is left outside the section about the old names. Run such a check in the same card as a rename.
