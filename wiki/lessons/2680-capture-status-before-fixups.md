# Lesson: save $? in a variable before any fix-up command in a group (#2680)
Topics: shell-and-scripts testing

A file written by a command may lack a final newline, so a marker echoed after it shares its last line. Save `rc=$?` right after the command, add the newline, then print the marker. Test with `printf x`, not `echo x`.
