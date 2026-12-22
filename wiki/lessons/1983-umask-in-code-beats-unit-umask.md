# Lesson: a program that sets its own umask ignores the unit's UMask=, so open a socket with an explicit mode option instead (#1983)
Topics: systemd security

hub.py calls `os.umask(0o077)` before it binds its socket, so a `UMask=0007` line in the unit would have no effect and the group could never connect. The fix that stays visible and testable is an option (`--socket-mode 0660`) that chmods the socket after bind, plus `RuntimeDirectoryMode=0750` and a static `User=`/`Group=`: with `DynamicUser=yes` the uid and gid are made up at start, so no other account can be put in the group. Check: `grep -n umask` in the program before you rely on `UMask=`.
