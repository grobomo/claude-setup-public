# Lesson: a step that reads a secret through script(1) must turn echo off itself, or the pty echo puts the typed text into the output log (#3815)
Topics: security

script(1) records the pty output. The pty echoes what the user types, so a pasted login code lands in run.log even without --log-in. The gsu-ask-check gate runs `stty -echo` inside the pty before the command, so the line still reaches the command's stdin but is never echoed. Test: feed a known code through the pty driver and grep the whole run dir for it.
