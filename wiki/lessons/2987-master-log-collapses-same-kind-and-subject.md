# Lesson: master-log collapses the same kind+subject within 10 min, so a test must move the clock (#2987)
Topics: shell-and-scripts testing

A second change with the same kind and subject inside 10 minutes becomes one `repeat` line, not a new line. A test that runs apply then undo back to back sees one line and wrongly fails. Set `MASTER_LOG_NOW` and add 11 minutes per run.

Also: a script that must be root can get a test hook (`SSH_TEST_NOROOT=1`, a movable `/etc/ssh`) plus fake `sshd`, `systemctl` and `getent` first in PATH, so it runs with no sudo and touches nothing.

When run through sudo, the line goes to root's own state dir unless `MASTER_LOG_DIR` is set.
