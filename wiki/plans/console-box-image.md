# Plan: a console box image that can run the Playwright driver (#4663, part of #1199)
<!-- Index: Console box image for the Playwright driver (#4663) || plan only: what the box needs, 2 options, build phases -->

Status: phase 1 done (driver reads CONSOLE_RUNNER_BROWSER_PATH, #4663); phases 2-4 open. No image is built yet.

## Problem
`modules/console-runner/Containerfile` ([0109](../decisions/0109-provider-console-access.md), #1304) installs only `python3`. `start-console-session.sh` runs `python3 -I run_survey.py` (and the change runner) in that image, so on VPS B the real `pw_driver.py` cannot run: there is no `playwright` module and no browser in the box. The driver test part B passes only in CI, where Chrome and Playwright are on the runner (README, "Driver test").

## What the box must hold
Each item is something the driver or the session script already needs.
- Python 3 and the `playwright` wheel, pinned in [dependencies](../inventory/dependencies.md) (1.65.3 and greenlet 3.5.6, `pip --require-hashes`, no unpinned install in the image).
- One chromium the driver can launch headless. `launch_options()` in `pw_driver.py` takes `CONSOLE_RUNNER_CHANNEL` only; it has no executable path, so option A below needs a small driver change.
- The shared libraries chromium needs (fonts, nss, libatomic: the browsing image already found `libatomic`, [0044](../decisions/0044-browser-container-built.md)).
- No Playwright browser download at run time: the box has no open network except the provider console (network lock, 0109), and a download is an unreviewed binary.
- Same base image digest, same non-root `runner` user (uid 1000), code still mounted read-only at `/code`, output only in `/out`.
- Chromium's own sandbox needs `SYS_CHROOT` back when `--cap-drop=all` is used (0044); `start-console-session.sh` must pass the same flag, and a test must show the line is there.

## Options
1. A: reuse the reviewed browsing packages. `dnf install epel-release chromium-headless libatomic` (signed RPMs, as `modules/browsing/Containerfile`) plus the pinned Playwright wheel. Pro: one reviewed browser source, signature checked by dnf. Con: Playwright 1.65.3 is built for its own chromium revision; a different major chromium over CDP usually works but is not promised, so a real-run test is the gate. Needs `executable_path` (or a `CONSOLE_RUNNER_EXECUTABLE` env) in `launch_options()`.
2. B: `playwright install chromium` at image build, hash-pinned by the build log. Pro: matched browser. Con: a new binary source, not in the dependencies list, not signed by dnf; it needs its own review and a cooldown rule.
3. C: base the box on the existing `localhost/claude-browser` image. Pro: no second browser build. Con: it runs chromium as PID 1 for a DevTools port, a different job; mixing the two couples their updates.

## Choice (proposed, to confirm in the build PR)
Option A. It adds no new binary source; the matched-version risk is checked by running part B of the driver test inside the built image, which is the only proof that counts. If that fails on a version mismatch, fall back to option B and write a decision record then.

## Phases
1. Driver: `launch_options()` reads an executable path from the environment (unset: unchanged); unit test beside the existing `launch_options` test.
2. Containerfile: add `epel-release`, `chromium-headless`, `libatomic`, the pinned wheel (`pip --require-hashes`); dependencies.md rows for the box; a static test that the Containerfile has no unpinned `pip install` and no `playwright install`.
3. Session script: pass `SYS_CHROOT` and the env for the browser path; extend `tests/test_console_session_start.sh` with the fake podman line check.
4. Real run: build the image on VPS B and run the driver test part B in it against the fake console; paste the output in the PR. If the browser version does not match, decision record and option B.

## Not covered here
Image size and update timing (follows the dependencies update policy); the credential folder (#4653, #4572); the Playwright download in CI (unchanged).
