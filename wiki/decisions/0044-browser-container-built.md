# 0044: Browser container as built (#187)
<!-- Index: 0044: Browser container as built (#187) || accepted -->

Status: accepted 2026-12-12 (the user said "ok, install" on #187). Supersedes [0043](0043-browser-packages.md), which stays as the vetting record.

## Context
0043 chose distro packages only (chromium-headless + python3-websockets, DevTools protocol). Building it showed facts 0043 did not have.

## What changed from 0043
- Version: chromium-headless 159.0.8154.58-1.el10_3, not 158. EPEL only carries 159 now (`dnf list --showduplicates` in the image).
- Cooldown exception: 159 was built 2026-12-09, inside the 7-day cooldown. Its RPM changelog says "fix 273 CVEs", so the security exception in the dependencies update policy applies.
- Repo: the image is plain x86_64, so it uses Fedora EPEL (key E37ED158, fingerprint 7D8D 15CB FC4E 6268 8591 FB26 33D9 8517 E37E D158, from epel-release 10-9.el10, which the AlmaLinux key signs). dnf checks every RPM signature (gpgcheck=1).
- Base image pinned by digest: AlmaLinux 10.3, `docker.io/library/almalinux@sha256:ccf217024b3d5e268cc208d1edb384a1edee6359370cf6ea1ecbc42254e57375`.
- Control runs inside the container (`podman exec`). Chromium 159 binds DevTools to the container's loopback and ignores `--remote-debugging-address`, so the host has no open port at all. This is stricter than the plan.
- Sandbox: `--cap-drop=all` alone stops Chromium's own sandbox (`sys_chroot` check fails). Adding back only `SYS_CHROOT` works: the renderer then runs in its own user and pid namespaces (checked in `/proc`).
- `--init`: without it, Chromium is PID 1 and ignores SIGTERM, so stopping took 5.3 s (SIGKILL). With it, 0.3 s.

## Choice
Keep option 1 with the changes above. Code: `modules/browsing/`.

## Why
Same reasons as 0043. Each change either follows from a measured fact or tightens the boundary. The one added capability (SYS_CHROOT) turns Chromium's own sandbox back on, which is a net gain.
