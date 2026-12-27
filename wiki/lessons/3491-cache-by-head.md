# Lesson: cache an immutable lookup by its head, and name each failure on stderr (#3491)
Topics: testing shell-and-scripts

A PR file list never changes for one head, so key the cache by review file name (it holds the head). Do not cache a failed lookup. A producer that exits 1 should say why in one stderr line.
