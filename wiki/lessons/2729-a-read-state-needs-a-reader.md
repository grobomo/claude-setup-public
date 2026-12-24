# Lesson: a read state nobody calls changes nothing (#2729)
Topics: comms-app workers

#2725 added read_at and POST /messages/{id}/read, but nothing called them, so 494 deadline-late messages stayed "waiting". A new state needs its first writer in the same plan. Here the writer marks a message read when the thing it warns about (the deadline) is no longer pending; a pending one stays unread.

Check: `tools/mark-hub-late-read --dry-run` prints counts; the batch cap (100) keeps one run short.
