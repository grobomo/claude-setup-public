# Run the comms-app browser check before you push (#670)
<!-- Index: Run the comms-app browser check before you push || tools/check-comms-app-browser: CI's Playwright check in the offline browser image (#670) -->

CI runs `modules/comms-app/tests/take-screenshots.sh` (Playwright, ~2700 lines of checks) on every comms-app change. A worker has no Chrome, so fixes used to be blind: push, wait 7-20 min, read the FAIL line, push again, and the 2 fix runs (MAX_FIXES) were gone (PR 396, 411, 448, 2026-12-15).

## Rule for workers

Touching anything under `modules/comms-app/`? Before every push run:

```
tools/check-comms-app-browser
```

Paste its FAIL lines (or "passed") in the PR body under "## Browser check". Exit 3 = skipped (not enough RAM, or auto-setup could not work): write the skip line in the PR; do not force it, and never lower `CHECK_MIN_MB`. Exit 1 = a check FAILED: fix it and run again. It takes 1-3 minutes.

## What it does

- Copies your worktree (uncommitted files too, no `.git`, no nested `.wt*` scratch worktrees, #4094) read-only into a throwaway container of the #187 browser image ([0043](../decisions/0043-browser-packages.md), [0044](../decisions/0044-browser-container-built.md)): `--network=none`, 700 MB cap, all capabilities dropped. Same flags as the app-pages shots ([0067](../decisions/0067-app-pages-browser-and-target.md)).
- Starts the image's headless Chromium and runs the same `take-screenshots.sh` and `take-screenshots.py` as CI. The script connects over the DevTools port when `PW_CDP_URL` is set (`run-in-browser-image.sh` sets it); otherwise it launches Chrome like CI.
- RAM admission ([#636](../plans/more-workers.md)): skips with a message when `MemAvailable` is under 800 MB.
- Playwright comes from a venv outside the container, mounted read-only (the image has no Playwright). Pins: `modules/comms-app/tests/playwright-req.txt`, same hashes as CI.

## Setup (automatic since #697)

The manager saves the image once: `podman save` of `localhost/claude-browser` to `/var/tmp/claude-browser-image/claude-browser.tar` (644; owner and hash come from the root-owned `/etc/claude-setup/browser-tar.env`, see [browser-tar-env.md](browser-tar-env.md); [0076](../decisions/0076-shared-browser-tar-in-var-tmp.md)).

Worker accounts need no manual step. When the image or the Playwright venv is missing, a normal run sets it up first and prints one line, e.g. `setup: loaded image, installed playwright`: it checks the tar (dir and tar owned by `BROWSER_TAR_OWNER`, not group/world-writable, sha256 equal to the pinned `BROWSER_TAR_SHA256`; otherwise exit 2, e.g. "setup: tar checksum mismatch"), loads the image from `BROWSER_TAR`, and pip-installs the pinned Playwright into `~/.cache/claude-setup/pw-venv` (needs network, no sudo). A lock file (`~/.cache/claude-setup/browser-setup.lock`, flock) keeps parallel runs from both loading; the second one waits up to 10 min, then re-checks.

It still exits 3 ("skipped", say so in the PR) only when setup cannot work: no readable tar, pip fails, the lock stays held, or RAM admission.

No-exec fallback (#4094, RCA 0049): when the kernel will not run the image's own binaries in your account (#694), the check no longer skips. It prints one `fallback: ...` line, copies Chromium and its libraries out of the image (`tools/lib/copy_browser_files.py`, about 400 MB in the temp dir, deleted at exit) and runs the same check on the host in a loopback-only user namespace (`unshare -Urn`, Chromium with `--no-sandbox`). There it has no memory cap and uses the host's fonts, so the #1033 font FAIL and layout FAILs can show: compare with a run of main. Exit 3 only if no user namespace is available either.

`tools/check-comms-app-browser --setup` is optional: it does the same and always re-runs the pip install (use it after the pins in `playwright-req.txt` change).

`tools/check-comms-app-browser --keep DIR` (#974) copies the screenshots to DIR after the run (pass or fail), so a UX walk can look at DIR/*.png. DIR must be new or empty and not a symlink; without `--keep` the screenshots are deleted on exit.

`tools/check-comms-app-browser --run SCRIPT DIR` (#1044) runs another script in the same container against the same sample-data app, instead of the CI screenshot checks: SCRIPT is a repo path (no `..`), called as `python3 -B SCRIPT BASE_URL /out` with `PW_CDP_URL` set. It prints the script's whole output and copies every regular file it wrote to /out into DIR (same rules as `--keep`). The UX walker's page facts use it: `--run modules/claude/role-agents/ux-walker/facts.py DIR` gives DIR/list.json and DIR/list.png.

## Same font as CI (#1033)

Every CI layout check is calibrated to the font CI's Chrome draws the app in: Liberation Sans (an Arial-compatible face; a 17 px probe text is 435.7 px wide there). The browser image has Noto Sans (458.8 px), so text wrapped differently and some layout FAILs showed only in CI. `run-in-browser-image.sh` (local only; CI never runs it) now points fontconfig at the shipped Liberation Sans in `modules/comms-app/tests/fonts` (from the signed AlmaLinux RPM, hashes in `SHA256SUMS`). CI is unchanged: forcing a shipped font in CI moved its layout and broke checks (PR 787).

The first log lines say what was drawn, e.g. `font: app sans-serif drawn in Liberation Sans, probe width 17px 435.7 (CI 435.7)`. Locally a different width is a FAIL (`#1033 font: local probe width ...`); in CI it is only a `WARN` (a runner font change must not block every merge): then update `CI_FONT_WIDTH` in `take-screenshots.py`. Offline test: `test_local_ci_font.py`.

## Known limits

- Chromium here is `headless_shell` from EPEL, not Google Chrome as in CI; a rare difference is possible. If CI and this disagree, trust CI and tell the manager.
- Not run end to end on a real worker account by the author (no podman there): see the PR.

Busy server (#951): if load > CPUs or free RAM < 700 MB, the check waits 90 s per step (not 30 s), runs a 600 s container and prints one "busy server" line. On a timeout FAIL it also prints loadavg and MemAvailable. A rc 255 with no output now says why it may have happened. Set `SHOT_TIMEOUT_MS` to override.
