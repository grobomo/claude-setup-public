# Lesson: open a secret file with O_NOFOLLOW and check fstat, not the path (#1993)
Topics: security

Checking a path with lstat and then opening it leaves a gap where the file can be swapped. Open with O_NOFOLLOW, then fstat the open descriptor (owner, mode 0600). Also build HTTP errors from the status code only, never from the URL or message, so a token cannot leak into logs.
