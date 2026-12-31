# Lesson: a `while read` loop skips a last line with no newline unless it ends `|| [ -n "$l" ]` (#4533)
Topics: shell-and-scripts testing
Source: #4533

A file whose last line has no trailing newline makes `read` return false after filling the variable, so the loop body never runs for that line. In the customer undo steps this hid the session key from the list and the removal. Fix the loops (`|| [ -n "$l" ]`) rather than appending a newline, so the read-only step stays read-only and the .bak copy holds the file unchanged. Test it with a fixture made by `printf` without a final newline.
