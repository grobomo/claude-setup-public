# Run the comms-app browser check before you push (#670)

CI runs `modules/comms-app/tests/take-screenshots.sh` (Playwright, ~2700 lines of checks) on every comms-app change. A worker has no Chrome, so fixes used to be blind: push, wait 7-20 min, read the FAIL line, push again, and the 2 fix runs (MAX_FIXES) were gone (PR 396, 411, 448, 2026-12-15).

## Rule for workers

Touching anything under `modules/comms-app/`? Before every push run:

```
tools/check-comms-app-browser
```

Paste its FAIL lines (or "passed") in the PR body under "## Browser check". Exit 3 = skipped (not enough RAM, or auto-setup could not work): write the skip line in the PR; do not force it, and never lower `CHECK_MIN_MB`. Exit 1 = a check FAILED: fix it and run again. It takes 1-3 minutes.

## What it does

- Copies your worktree (uncommitted files too, no `.git`) read-only into a throwaway container of the #187 browser image ([0043](../decisions/0043-browser-packages.md), [0044](../decisions/0044-browser-container-built.md)): `--network=none`, 700 MB cap, all capabilities dropped. Same flags as the app-pages shots ([0067](../decisions/0067-app-pages-browser-and-target.md)).
- Starts the image's headless Chromium and runs the same `take-screenshots.sh` and `take-screenshots.py` as CI. The script connects over the DevTools port when `PW_CDP_URL` is set (`run-in-browser-image.sh` sets it); otherwise it launches Chrome like CI.
- RAM admission ([#636](../plans/more-workers.md)): skips with a message when `MemAvailable` is under 800 MB.
- Playwright comes from a venv outside the container, mounted read-only (the image has no Playwright). Pins: `modules/comms-app/tests/playwright-req.txt`, same hashes as CI.

## Setup (automatic since #697)

The manager saves the image once: `podman save` of `localhost/claude-browser` to `/var/tmp/claude-browser-image/claude-browser.tar` (644; owner and hash come from the root-owned `/etc/claude-setup/browser-tar.env`, see [browser-tar-env.md](browser-tar-env.md); [0076](../decisions/0076-shared-browser-tar-in-var-tmp.md)).

Worker accounts need no manual step. When the image or the Playwright venv is missing, a normal run sets it up first and prints one line, e.g. `setup: loaded image, installed playwright`: it checks the tar (dir and tar owned by `BROWSER_TAR_OWNER`, not group/world-writable, sha256 equal to the pinned `BROWSER_TAR_SHA256`; otherwise exit 2, e.g. "setup: tar checksum mismatch"), loads the image from `BROWSER_TAR`, and pip-installs the pinned Playwright into `~/.cache/claude-setup/pw-venv` (needs network, no sudo). A lock file (`~/.cache/claude-setup/browser-setup.lock`, flock) keeps parallel runs from both loading; the second one waits up to 10 min, then re-checks.

It still exits 3 ("skipped", say so in the PR) only when setup cannot work: no readable tar, pip fails, the lock stays held, or RAM admission.

`tools/check-comms-app-browser --setup` is optional: it does the same and always re-runs the pip install (use it after the pins in `playwright-req.txt` change).

`tools/check-comms-app-browser --keep DIR` (#974) copies the screenshots to DIR after the run (pass or fail), so a UX walk can look at DIR/*.png. DIR must be new or empty and not a symlink; without `--keep` the screenshots are deleted on exit.

## Same font as CI (#1033)

CI (Ubuntu) and the local image resolve `sans-serif` to different fonts, so text wrapped differently. take-screenshots.py probes both on a blank page: the machine's own `sans-serif` and the shipped DejaVu Sans (tests/fonts, as `TestSans`). If the widths differ (the local image) it forces `TestSans` on every page; if they match (the CI runner already uses DejaVu) it changes nothing, because forcing there shifted the layout and failed #281 and #956 (run 50023846321). The log has two `font:` lines: loaded fonts with both widths, and whether it forced. A FAIL "TestSans did not load" means the shipped font broke. `TEST_NATIVE_FONT=1` never forces.

## Known limits

- Chromium here is `headless_shell` from EPEL, not Google Chrome as in CI; a rare difference is possible. If CI and this disagree, trust CI and tell the manager.
- Not run end to end on a real worker account by the author (no podman there): see the PR.

Busy server (#951): if load > CPUs or free RAM < 700 MB, the check waits 90 s per step (not 30 s), runs a 600 s container and prints one "busy server" line. On a timeout FAIL it also prints loadavg and MemAvailable. A rc 255 with no output now says why it may have happened. Set `SHOT_TIMEOUT_MS` to override.
