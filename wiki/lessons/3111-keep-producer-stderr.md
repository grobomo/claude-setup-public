# Lesson: never send a child's stderr to /dev/null; keep the last line for the failure message (#3111)
Topics: testing

A FAIL line with no reason costs a debug session. Capture stderr in a temp file, print its last line, remove the file on every path. Give "no source" its own exit code (3) so it is a SKIP, not a failure.
