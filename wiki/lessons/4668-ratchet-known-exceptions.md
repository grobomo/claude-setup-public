# Lesson: to stop a pattern from spreading, list today's uses with their counts and fail on any new one (#4668)
Topics: testing
A test that bans a pattern outright fails on day one. Listing the known files with a per-file line count lets the test go in now, refuses any new use (even in a known file), and the list only shrinks as files are fixed. Count per file, not per file name: a file-name allow-list lets a second edit in the same file through (the mutation in #4668 proved the count catches it).
