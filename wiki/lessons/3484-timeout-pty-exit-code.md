# Lesson: kill a pty child with timeout -k and read its exit from a file (#3484)
Topics: shell-and-scripts testing

A pipeline loses the exit code of its first stage in sh. Run `timeout -k 2 N script ...` in a brace group and write `$?` to a temp file. script(1) ignores TERM here, so the code is 137 (KILL), not only 124. It also leaves no newline, so print one before your message.
