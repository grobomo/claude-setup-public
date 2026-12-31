# Lesson: a two-container podman test needs no pod, may meet a host that cannot exec in Alpine, and must delete its temp-HOME store (#4424)
Topics: testing
<!-- Index: Alpine client container traps (#4424) || no pod infra image; musl exec probe; podman unshare rm of the temp store -->

Four traps met while building tools/run-quickstart-ish-steps (Alpine as the iSH stand-in, next to an sshd container):
- `podman pod create` needs the pod infra image; on the worker host its infra container died with "/catatonit: No such file or directory". `--network container:SSHD_NAME` gives the client the same localhost with no pod. Remove the client first, then the sshd one: one `podman rm -f A B` call left the sshd container running.
- On the same host every exec inside an Alpine container fails with "not found" (busybox as PID 1 runs, `/bin/busybox true` does not; `--security-opt seccomp=unconfined` does not help; AlmaLinux containers are fine). Probe with `podman run --rm IMAGE sh -c '/bin/busybox true'` and skip with that reason, so the test is proven where it works (CI) and does not fail here.
- A mounted `mktemp -d` dir under /tmp can be noexec: run the driver as `sh FILE`, and copy an SSH_ASKPASS helper into the container before ssh execs it.
- Under the hermetic header the test has a temp HOME, so podman makes a fresh store there; its files belong to sub-uids and the runner's cleanup fails with "Directory not empty". Delete it in the EXIT trap with `podman unshare rm -rf "$HOME/.local/share/containers"`, guarded by the runner's `rlt-home-` prefix.
