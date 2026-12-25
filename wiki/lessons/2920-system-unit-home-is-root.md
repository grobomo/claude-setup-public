# Lesson: in a system unit %h is always /root, so a per-user path needs User= and $HOME (#2920)
Topics: systemd

The user-unit form `%h/claude-setup-public/...` copied into a system unit points at /root, even with User= set (systemd.unit(5): %h is not influenced by User=). Set User= (here in an installer drop-in, since the name is per-host) and use `$HOME` inside `/bin/sh -c`; systemd.exec(5) sets HOME for units with User=.
