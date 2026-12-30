# Lesson: with a throwaway HOME, ssh-keygen -R needs -f and ssh needs HostKeyAlias to find the entry (#4195)
Topics: testing
<!-- Index: ssh-keygen -R in a throwaway HOME (#4195) || wrapper adds -f; HostKeyAlias makes the mapped-port key land under the plain IP -->

The phone-side Uninstall boxes of the customer quickstart run `ssh-keygen -R ${S#*@}`. In tools/run-quickstart-ssh-steps the sshd container listens on a mapped port, so ssh saves its host key as `[127.0.0.1]:PORT`, which `-R 127.0.0.1` does not match. Two fixes, both in the throwaway setup, not in the guide: `HostKeyAlias 127.0.0.1` in the throwaway ssh_config, and an `ssh-keygen` wrapper that adds `-f THROWAWAY/known_hosts` to a `-R` call (like ssh, ssh-keygen reads the passwd home, not $HOME, so without `-f` it would edit the real known_hosts). The run checks the sha256 of the real known_hosts before and after.

Check: `bash tests/test_run_quickstart_ssh_steps.sh`; a guide copy without the remote sed box exits 1 with `FAIL uninstall`.
