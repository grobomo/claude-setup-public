# Lesson: send a secret to a remote host on ssh stdin, never in argv (#3570)
Topics: security

argv is visible in `ps` and shell history; stdin is not. Put a fixed command in argv, the secret on stdin, and `umask 077` first so the file is born 0600. Test with a fake ssh that records argv and stdin.
