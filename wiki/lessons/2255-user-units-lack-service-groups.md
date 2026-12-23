# Lesson: a user unit lacks groups added after login; wrap ExecStart in sg (#2255)
Topics: systemd
A systemd user manager keeps the groups it started with. `sg GROUP -c CMD` re-reads /etc/group, so the unit reaches a group-owned socket. Test the no-env path with `env -i`: a KeyError traceback hides behind your own shell's variables.
