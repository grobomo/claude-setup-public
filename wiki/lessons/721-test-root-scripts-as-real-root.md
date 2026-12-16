# Lesson: test a root script as real root in a container; hooks are ignored there (#721)

A root script that ignores test hooks (fake ROOT, fake commands) when it runs as root is safer, but a container test runs as root too. Two things followed: the fake `systemctl` on PATH was never used (the script sets its own PATH), so the test replaced `/usr/bin/systemctl` inside the throwaway container; and `ROOT=` did nothing, so the test used the real /etc and /var/log, which is fine only in a container.

Also: a logrotate stanza for a file that another file already lists is a fatal "duplicate log entry" that stops ALL rotation. So `check` must dry-run (`logrotate -d`) the whole /etc/logrotate.conf, not just our files; a duplicate in a file we do not own is found only that way. Never use bare `logrotate -f` to test (it forces every config).

Check: a mutation that leaves `/var/log/secure` in the rsyslog stanza makes the container test fail; `rotate 7` -> `rotate 70` first slipped through a substring `grep` and needed `grep -x`.
