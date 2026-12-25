# Lesson: put the master-log write in backup(), not main(), because ship-backup imports it (#2970)
Topics: master-log hub

modules/restore/ship-backup calls backup() as a library, so a line written only in the CLI main() would miss the real backup job. restore() shares _copy() but must stay quiet, so the write sits in backup(), not _copy().
