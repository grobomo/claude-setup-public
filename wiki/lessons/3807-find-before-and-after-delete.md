# Lesson: for items the tool cannot delete, give a read-only --find so the "gone" check is a command, not a grep by eye (#3807)
Topics: security shell-and-scripts

A manual deletion step needs a check that prints one stable line (`found 0 files`) and exits 1 while something is left. Walk without following symlinks and refuse a DIR in the repo, as the delete modes do.
