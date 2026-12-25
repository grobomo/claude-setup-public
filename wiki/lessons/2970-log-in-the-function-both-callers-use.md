# Lesson: put the master-log write in backup(), not main(), because ship-backup imports it (#2970)
Topics: shell-and-scripts testing
<!-- Index: Lesson 2970: log in backup(), not main() || ship-backup imports the function -->

modules/restore/ship-backup calls backup() as a library, so a line written only in the CLI main() would miss the real backup job. restore() shares _copy() but must stay quiet, so the write sits in backup(), not _copy().
