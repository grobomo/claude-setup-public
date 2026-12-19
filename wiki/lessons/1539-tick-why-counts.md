# Lesson: a writer and its reader must agree on the format; test the pair (#1539)
Topics: router

The router wrote letters only ("B,H") while the reader expected counts ("B:55,H:45"), so the merge-backlog rule never fired. Write the row in the form the reader parses, and keep a test on the written row.
