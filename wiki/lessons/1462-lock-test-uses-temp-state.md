# Lesson: a test of a shared lock must point XDG_STATE_HOME at a temp dir (#1462)
Topics: shell-and-scripts

The merge lock lives under XDG_STATE_HOME. A deploy-main test that does not set it would take, or collide with, the real lock of the running sweep. Export a temp XDG_STATE_HOME at the top of the test; then hold the lock with `exec 8>FILE; flock -n 8` to fake a busy merger.
