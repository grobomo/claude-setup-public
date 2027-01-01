# 0332: Console box: how the image is built and pinned (#4702, part of #1199)
<!-- Index: 0332 Console box build and pin || option b: build once, pin the saved tar by sha256 -->
Topics: security deploy-and-services

Status: proposed. Needs the manager's or user's "ok" before the build cards start. Plan: [console-box-image](../plans/console-box-image.md) (#4663).

## Context
Every console session runs one `podman run` of the image named in `/etc/console-runner/image.conf`, digest only, never a tag ([0109](0109-provider-console-access.md), `install-console-runner.sh` takes the one `FROM` line of the Containerfile). Today that is the bare AlmaLinux base plus `python3`. The plan adds chromium, libraries and the Playwright wheel, so the box is now something we build, and the question is what pins it.

## Facts measured here (podman 6.1.4, rootless, the base digest above)
- The base image has `python3` (Python 3.12.16): `podman run BASE python3 -V` works.
- A locally built image runs by `localhost/NAME@sha256:DIGEST` when DIGEST is `podman image inspect --format '{{.Digest}}'`. The image ID (`.Id`) is not accepted in that form: podman tries to fetch it from a registry on localhost and fails.
- Two builds of the same Containerfile (even with `--no-cache`) give two different digests. A digest therefore pins "what was built that day", not "what the Containerfile says".
- `podman save` then `podman load` of the same image gives a different `.Digest` (oci-archive and docker-archive both). So the digest is read after the load; the thing that stays fixed is the tar file.
- Sizes: a trivial image saved as oci-archive is about 70 MB, docker-archive about 195 MB. With chromium expect several hundred MB.

## Options
- (a) `install-console-runner.sh` builds the Containerfile as the `console-runner` user and writes `NAME@sha256:DIGEST` to `image.conf`. Pro: one step; no artifact to move. Con: the install runs dnf against the network as root-adjacent code, and the result is unreviewed: `dnf install chromium-headless` takes whatever the repo has that minute, so the pin only records what happened. A reviewer cannot check it from git. The install needs network and minutes, and a failed build fails the install.
- (b) Build once on a build host, `podman save --format oci-archive`, record the tar's sha256 in a gsu steps file (the same way the `pw_driver.py` pin is done in the steps file). The install checks the sha256, runs `podman load` as `console-runner`, reads `.Digest`, and writes that to `image.conf`. Pro: what runs is exactly the tested artifact; the reviewed file holds the hash (reviewable in a PR); the install needs no network and does no dnf; a swapped tar is refused before load. Con: a tar to move and store (hundreds of MB, outside git); rebuilding is a deliberate act with a new hash and a new steps-file line (that is the point, it is the update gate).
- (c) Keep the base image; mount a pinned wheel and a pinned browser read-only. Pro: the image never changes, only the mounted files are pinned. Con: chromium is not one file: it needs its shared libraries (nss, fonts, libatomic), so the mount becomes a second root file system; loader paths, SELinux labels and the `SYS_CHROOT` sandbox all get harder; it is a home-made image format. No saving over (b).

## Choice
(b). It is the only option where the hash a reviewer reads in git is the hash of the bytes that run. Under (a) and (c) the reviewed text does not determine the running bytes.

## Box user
Inside the box: the existing non-root `runner`, uid 1000 (plan, 0109), `USER runner`, code read-only at `/code`, output in `/out`, `--cap-drop=all` with only `SYS_CHROOT` added back for chromium's own sandbox ([0044](0044-browser-container-built.md)). On the host: the existing `console-runner` user runs both `podman load` and `podman run`, so the image lives in that user's rootless storage and no other account (and not root) can start it. The build host uses its own throwaway user, not `console-runner`.

## Build cards, in order
1. Installer and its test: `install-console-runner.sh` takes the tar path and sha256 from the steps file, refuses a mismatch before any load, loads as `console-runner`, writes `NAME@sha256:DIGEST` to `image.conf`; the Containerfile `FROM` check stays for the base. Fake-podman test: wrong hash refused with no load; right hash writes the digest line; a tag is refused.
2. Session script: `start-console-session.sh` keeps reading `image.conf` (already digest only); adds `SYS_CHROOT` and the browser-path env; fake-podman test of the flags.
3. Steps-file pins: the gsu steps file gets the tar sha256 line beside the `pw_driver.py` pin, and [dependencies](../inventory/dependencies.md) rows for the box (tar sha256, chromium and wheel versions, update policy).
4. Containerfile packages: as the plan's phases 1 and 2 (driver `executable_path` env, `epel-release`, `chromium-headless`, `libatomic`, wheel with `--require-hashes`, static test: no unpinned `pip install`, no `playwright install`). Then build on the build host, run driver test part B inside it, save the tar, paste its sha256.
Cards 1 and 2 can go in either order; 3 needs 4's tar; 4 ends with the real run.

## Not checked
- Community opinion (Reddit, Stack Exchange) on pinning locally built podman images is not in this record: workers have no Reddit access. It was asked through the broker (see the PR); the record stands on the measurements above and can be superseded.
- Whether `podman load` as `console-runner` on VPS B behaves as here (same podman major, different storage): card 1's real run checks it.
