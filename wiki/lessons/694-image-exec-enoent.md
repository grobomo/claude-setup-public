# Lesson: in claude3's account the browser image cannot exec many of its own binaries, and the cause is not found yet (#694)

Symptom: in rootless podman, `/pw/playwright/driver/node --version`, `/usr/bin/strings`, `/usr/bin/readelf` and the image's `headless_shell` fail with ENOENT ("cannot execute: required file not found", rc 127), while the files exist and `ld-linux-x86-64.so.2 FILE` runs them fine. Survey of `/usr/bin` in the image: 60 of 202 ELF files fail (binutils, fontconfig, pango, pipewire, polkit, coreutils), 142 work (bash, curl, python3.12, gawk). Same result on every run.

What this narrowed down (all measured on this machine, #694):
- Not the interpreter. PT_INTERP is `/lib64/ld-linux-x86-64.so.2` for working and failing files alike, and a copy of ld.so itself (it has no PT_INTERP) also fails. A fresh copy of a working binary (bash, python) in /tmp fails too, by path or by fd (`execve(fd)`), and a `#!` script whose interpreter is a working binary fails when the script is in /tmp but works for the image's own `/usr/bin/ls`.
- Not the image or storage: a throwaway `podman --root` store loaded from `podman save` behaves the same.
- Not podman options: `--privileged`, `--user root`, `--security-opt seccomp=unconfined`, `label=disable`, `--userns=host`, `--cgroups=disabled`, `--tmpfs /tmp:exec`, `--read-only`, ulimits: no change. Plain `chroot` of the mounted image inside `podman unshare` fails the same, so crun is not the cause.
- Not ELF content: program headers of failing and working files look alike, and a copy has the same bytes as its working original.
- Host side is fine: the same files exec on the host (node reaches the loader and complains about libatomic), and exec of a copy works in a plain user namespace (`podman unshare`, `unshare -Ur`). SELinux is permissive (`/sys/fs/selinux/enforce` = 0) and file labels match.

Still open (needs the manager's account to compare, or root): `/sys/kernel/security/ima/policy` and audit log (IMA, EVM and the BPF LSM are enabled; not readable as a worker), and the same survey (`/usr/bin` ELF files exec'd in the image) run under the manager's account to see if it also finds a failing set.

Workaround: none that keeps Chromium working (`headless_shell` fails too). `tools/check-comms-app-browser` now runs a preflight (`node --version` in the image) and exits 3 "skipped" with a pointer here, instead of a confusing crash; say so in the PR.

**Lesson:** when "required file not found" appears for a file that exists, ENOENT can come from the interpreter OR from the kernel refusing the file itself. Test the matrix in a few cheap steps: a copy of a working binary, exec by fd, a binary with no interpreter (ld.so), and a plain chroot. Each result removes a whole family of causes before anyone touches storage or reinstalls.

Check: `podman run --rm localhost/claude-browser /usr/bin/strings --version` prints version text when fixed (rc 127 now).
