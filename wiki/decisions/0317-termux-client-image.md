# 0317: the Android (Termux) test client is the Termux project's own image, pinned by digest (#4463)
<!-- Index: 0317 Termux client image for the quickstart Android test, pinned by digest (#4463) || accepted -->

Topics: testing
Status: accepted 2026-12-30

## Context
Card #4463 (of #1199) runs the Android box of quickstart step 2 and the step 3 to 7 boxes in a Termux container (tools/run-quickstart-termux-steps), as #4424 did for iSH with Alpine. Rule 6: review a third-party image before the first pull.

## Options
1. `termux/termux-docker` from Docker Hub: the image the Termux project publishes for running Termux on a PC or in CI. It has the real Termux `pkg`, the Android-style paths and the Termux package repo.
2. Build our own image from an Alpine or Debian base with a fake `pkg`. Proves nothing about Termux's `pkg install openssh`.
3. A real Android emulator. Heavy, needs KVM, far out of scope for a test.

## Choice
Option 1, tag `x86_64`, pinned by digest `sha256:828fff1205f91d55b54ff9c6dd9e4db144dda318ef27220ced85f7d6d7edb848` (one amd64 image, pushed 2026-12-13 by the Docker Hub user `grimler`, a Termux maintainer, namespace `termux`; about 50 MB compressed, 14 stars, over 200k pulls). Source: the Termux project's `termux-docker` repository. The image is test-only and never shipped.

## Review (rule 6)
- Source and maintainer: the `termux` namespace on Docker Hub, pushed by a Termux maintainer. Docker Hub only: a pull from ghcr.io for the same name was refused (403).
- Runs under rootless podman: yes (checked on the worker host). It starts as uid 1000 `system` with the Termux PATH, HOME and PREFIX; `pkg` refuses to run as root, so the tool runs the driver with `podman exec --user system`.
- It runs only inside our throwaway container, on a podman network shared with a throwaway sshd container. No secret is mounted into it.
- The image is older than the Termux package repo: `pkg install openssh` alone gives an ssh-keygen that cannot link (`libcrypto.so.4` not found). The tool runs `pkg upgrade -y` first as setup (not a guide box). A phone with an old Termux can hit the same; see the PR for the follow-up.
- Risk: Docker Hub anonymous pulls are rate limited (decision 0089 moved CI off it). The tool skips (exit 2, the test skips) when the pull fails; a ghcr.io mirror like 0120 can be added later.

## Why
The real `pkg` and the real Termux openssh package are what the customer's phone runs; only that catches a broken Android step.

## Undo
Delete the tool, test, conf line and the inventory row.
