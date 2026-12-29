# Lesson: in a script that changes HOME, run podman with the real HOME, and read container logs from k8s-file (#3826)
Topics: testing shell-and-scripts

tools/run-quickstart-ssh-steps exports a throwaway HOME for the ssh steps. Its EXIT trap then ran `podman rm -f` with that HOME, which is an empty podman store: it printed nothing, exited 0 and left the sshd container running (8 leaked containers before it showed). Also, on this host podman's default log driver is journald and `podman logs` of a detached container is empty, so a readiness wait on the log never ended: start with `--log-driver k8s-file`. Last, ssh reads its config from the passwd home, not $HOME: a wrapper `ssh -F FILE` first in PATH is the way to give ssh-copy-id a port.

Check: `podman ps -a` is empty after the test run (the test compares before and after).
