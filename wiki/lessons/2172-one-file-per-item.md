# Lesson: a directory of one-file-per-item beats an appended shared file (#2172)
Topics: security

GitHub ignores merge drivers, so any file every PR appends to conflicts. Give each PR its own file and have the reader merge them (0065, 0176). Read git trees by mode, not the working tree: a symlink blob is mode 120000.
