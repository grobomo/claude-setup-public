# Lesson: the Termux container image is older than the Termux repo, so pkg install openssh alone gives a broken ssh-keygen (#4463)
Topics: testing
<!-- Index: Termux image needs pkg upgrade (#4463) || pkg refuses root; no /bin/sh for askpass; stale libcrypto -->

Traps met while building tools/run-quickstart-termux-steps (the Termux project's container image next to an sshd container):
- `pkg` refuses to run as root ("Cannot run 'pkg' command as root"): `podman exec --user system`. The image has no /bin/sh, so an SSH_ASKPASS helper needs the shebang `#!/data/data/com.termux/files/usr/bin/sh`.
- With the image of 2026-12-13, `pkg install openssh` installs, but `ssh-keygen` fails with `library "libcrypto.so.4" not found`: the openssh package needs a newer openssl than the image has, and its dependency line does not say so. `pkg upgrade -y` first fixes it. A phone with an old Termux can meet the same; a follow-up card may add `pkg upgrade` to the guide's Android box.
- The container user is not the host user mapped to root: `chmod 755` the mounted dir and `644` the box files, or Termux cannot read them.
- A whole run takes 1.5 to 4 minutes on a busy host (pkg upgrade and pkg install download packages): the test uses `timeout 560` per run and 2 runs.
