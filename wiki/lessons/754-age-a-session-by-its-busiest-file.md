# Lesson: age a log dir by the file that is written all session long, not by the dir's own mtime (#754)

To delete old sudo I/O sessions, the first idea is `find DIR -type d -mtime +N`. A dir's mtime changes only when an entry is added or removed inside it, not when a file in it grows. A long session's dir looks older than it is, and every parent dir's mtime jumps when a child is deleted. The `timing` file is written for the whole session (sudoers(5), "I/O LOG FILES"), so its mtime is the session's last activity, and finding it works for any `iolog_file` layout.

Also: "never follow symlinks" needs a test that would fail if links were followed. A link to an outside dir that itself looks like an old session did it; links to plain dirs passed even with `find -L`, because a second guard caught them (mutation check, #754).

Check: `mkdir d; touch d/f; sleep 2; echo x >> d/f; stat -c '%Y %n' d d/f`: the dir's time is older than the file's.
