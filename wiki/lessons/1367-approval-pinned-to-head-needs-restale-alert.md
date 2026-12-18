# Lesson: an approval pinned to a commit goes stale when anyone pushes, so alert on the stale case too (#1367)
Topics: workers review

PR 1015 was approved at one head; the manager then pushed a workflow file. The `.ok` file is per head, so the new head looked unapproved and the "approved but protected" alert stayed silent for 8 h. When a gate keys on an exact commit, ask what happens when the commit changes under it, and make that case speak.

Check: `bash tests/test_route_merge_green_prs.sh` ("#1367" lines).

Source: #1367, #805, #1067.
