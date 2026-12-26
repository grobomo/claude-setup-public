# Lesson: a path that creates tasks must set the same hold as the other creators (#3336)
Topics: testing
When a second code path creates hub tasks (the follower next to import_board), copy the hold rule too, and gate it on the cutover word so it stops once the hub owns the pair.
