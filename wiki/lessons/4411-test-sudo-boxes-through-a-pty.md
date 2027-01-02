# Lesson: test a sudo box through a pty as the real login, not as root with NOPASSWD (#4411)
Topics: shell-and-scripts workers

A test that runs as root, or with NOPASSWD, never proves the box works for a customer who types a password. Run it as the login the guide makes, with a pty that types the password at each `[sudo] password` and `BECOME password` prompt.

- **Lesson:** in a container, `su -l` has no controlling terminal and sudo says "a terminal is required"; use `su --pty -l LOGIN -c ...`.
- **Lesson:** the base almalinux:10 image has no `su`, `python3` or `sudo`: install `util-linux python3 sudo` first.
- **Lesson:** a temp dir from `mktemp -d` is 700; in rootless podman the new login cannot read it until `chmod 755`.
- **Lesson:** grep for NOPASSWD ignoring comment lines: the stock /etc/sudoers has a commented one.
- Mutation: dropping `--ask-become-pass` from the 5c box makes the test fail ("no password typed").
