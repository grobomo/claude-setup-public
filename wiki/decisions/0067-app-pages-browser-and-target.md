# 0067 App-pages check: browser and page target (#534)
<!-- Index: 0067 App-pages check: browser and page target (#534) -->

Status: accepted 2026-12-15 (manager, on merge of PR 344); was proposed 2026-12-15 (claude2, card #534; manager accepts on merge). Part of #224.

## Context
The `app-pages` health check (#528) screenshots each todo app page and asks Haiku if any page looks broken. It is built and off (`checks.conf` line commented). Two of its three blockers are decided here; the third (per-check timeout) is #532.
- Browser: `take-app-page-shots.py` uses Playwright with `channel="chrome"`, like the CI screenshots ([0034](0034-playwright-screenshots-in-ci.md)). The server has neither: `python3 -c 'import playwright'` -> ModuleNotFoundError; `rpm -q chromium chromium-headless` -> not installed (2026-12-15).
- Target: the live app has a TOTP login (`login_gate.py`). Manager decision on the card: never the live app, no auth bypass. The target is a throwaway copy with sample data, like `modules/comms-app/tests/take-screenshots.sh` (fake `gh`, fake board, app on 127.0.0.1, a free port).
- Memory: 2.4 GiB total, about 1.5 GiB available (`/proc/meminfo` MemAvailable 1493280 kB, 2026-12-15). 0034 already said "this server has too little RAM for a browser" for a full test run.

Found while reading: the server already has a vetted headless browser. #187 built `localhost/claude-browser` ([0043](0043-browser-packages.md), [0044](0044-browser-container-built.md)): AlmaLinux 10.3 base pinned by digest, `chromium-headless` 159 from EPEL (GPG-checked RPMs), rootless Podman, 600 MB memory cap, and `control-browser.py` already takes PNGs over the DevTools protocol (`Page.captureScreenshot`). So it is option (d) below.

## Options
Every option uses the same target: the sample-data copy of the app started by the check itself, on loopback, stopped after the run.

(a) Playwright + its Chromium on the server.
- Install: `playwright==1.65.3` wheel, 51 MB (PyPI JSON, manylinux1_x86_64), plus a browser: `channel="chrome"` needs Google Chrome (third-party RPM repo, not vetted), or `playwright install chromium` downloads Microsoft's build from its CDN (not RPM-signed; a new supply chain next to EPEL).
- RAM: Chromium starts at about 150 MB before a page loads and 200-400 MB per capture (community figures, below); no cap unless we add one.
- For: the existing script runs unchanged.
- Against: a second browser stack on the server when one is already vetted; outside 0043's trust path ("fewest new parties to trust").

(b) Scheduled CI job (has Chrome) + server judge.
- A `schedule:` trigger on `take-screenshots.yml` (or a sibling) uploads PNGs; the server check downloads the newest artifact (`gh run download`), fails if it is older than about 12 h, and runs the Haiku judge on it (Claude runs on the server, not in CI: no API key in CI).
- RAM on server: none. Install: none.
- Against: it tests main on an Ubuntu runner, not the server's Python and OS, so it duplicates what the per-push CI run already shows. It adds a network dependency (GitHub API) to a health check, Actions minutes every run, and a workflow edit a worker cannot push (worker-notes, #438). GitHub also disables scheduled workflows in public repos after 60 days without activity (docs, below).

(c) curl only, no browser.
- Fetch each page of the sample-data copy; fail on non-200, a Python traceback or error text in the HTML, or a referenced CSS/JS asset that is not 200.
- RAM/install: none; no Haiku cost.
- Against: misses what the card is for. The pages load their data with JavaScript (47 `fetch(` calls in `modules/comms-app`), so a JS error, a blank page or overlapping controls all return 200 with fine HTML. It also has nothing for Haiku to judge.

(d) The #187 browser image, in a second throwaway container, offline.
- `podman run --rm --network=none --memory=600m --cap-drop=all --cap-add=SYS_CHROOT --security-opt=no-new-privileges`, the repo mounted read-only, an output dir mounted for the PNGs. No profile or log volume: it never sees the user's logins.
- Inside: start the sample-data app on the container's loopback (the app is stdlib-only Python: `grep '^import'` on `modules/comms-app/*.py`), then Chromium. `--network=none` works because the sample copy needs no network (fake `gh`).
- Screenshot: `control-browser.py shot` exists; the follow-up adds a 390x844 phone viewport (`Emulation.setDeviceMetricsOverride`) and a loop over the pages.
- Install: none new (same image). RAM: capped at 600 MB, released when the container exits, before the Haiku call starts.
- Against: code to adapt (the shot helper speaks DevTools, not Playwright); the image must exist in the Podman store of the account that runs the health timer.

## Community advice (rule 7)
Community opinion, not official docs.
- Reddit, via summarize-reddit-quarantined (run by the manager; the reader is not installed for workers), 2026-12-15. r/selfhosted "headless chromium screenshot monitoring playwright container": no relevant threads. r/webscraping "playwright vs chromium headless screenshot docker" (past year): no thread recommends adding Playwright for own-app screenshots; the best-scored relevant post (score 29) moved off Playwright/Chromium to plain HTTP clients for a 256 MB footprint; the other threads are about bot detection, which does not apply to our own sample-data app. Weak evidence (titles and snippets only), and it agrees with the choice: reuse the #187 image, no new software.

Other practitioner sources:
- Chromium on a 2 GB VPS is "tight": one team hit segfaults on tall pages and advises swap, closing the browser after each job, and a small page count: https://dev.to/allscreenshots/debugging-chromium-crashes-when-taking-full-page-screenshots-with-playwright-43k1 , https://cloudzy.com/blog/how-to-fix-playwright-puppeteer-out-of-memory/
- Baseline about 150 MB before a page loads, memory grows unevenly; restart browsers instead of keeping them: https://dev.to/rendershot/headless-chromium-at-scale-four-fixes-for-a-fleet-that-kept-eating-ram-1mdp
- Container `/dev/shm` defaults to 64 MB, too small for Chromium (the #187 image already uses `--shm-size=256m`): same cloudzy post.
- 200-400 MB per capture; mask dynamic regions to avoid false alerts: https://dev.to/samreid/how-to-build-a-visual-uptime-monitor-with-go-and-headless-chrome-16nj
- A GitHub Actions cron is the common simple start for screenshot monitoring; per-run billing rounds up to a minute: https://sematext.com/blog/guide-for-catching-regressions-with-github-actions-and-cicd-monitors

Existing projects (search "self-hosted page screenshot monitoring headless chrome github"): changedetection.io (https://github.com/dgtlmoon/changedetection.io), einoko/watchdog (https://github.com/einoko/watchdog), browserless (https://github.com/browserless/browserless). All are whole services with their own browser stack and pixel diffing; none adds a model judge or our sample-data target, and each would need a rule 6 review and more RAM than a one-shot container. Not used.

## Choice
(d): reuse the #187 browser image in a throwaway, offline container that runs both the sample-data app and Chromium. (c)'s HTTP checks may run first inside the same script as a cheap pre-check, but they do not replace the browser.

## Why
- No new software: the image and its packages are already vetted and pinned (0043/0044). (a) would add a second, less trusted browser stack.
- Tests the server's own image and OS, every 6 h, which (b) cannot, and needs no network: `--network=none` is stricter than the live browser container.
- Bounded RAM: 600 MB cap, gone when the container exits; the Haiku call runs after it. Community reports put one capture at 200-400 MB, so the cap fits one page at a time.
- (c) alone cannot see the breakage the check exists for (blank page, JS error, overlap).

## Consequences
- Follow-up card (build, then enable): (1) a shot script that runs the container as above, keeps the `SHOT URL DIR` contract of `check-app-pages.sh` (or replaces the URL with "sample"), phone viewport, one PNG per page; (2) a test with a fake `podman`; (3) measure peak RAM of one real run (`podman stats` or the cgroup `memory.peak`) and the run time, and set the check's `TIMEOUT=` (#532) from it; (4) check `podman image exists localhost/claude-browser` as the health timer's user, skip (not fail) with one line if it is missing; (5) then uncomment the `checks.conf` line.
- `take-app-page-shots.py` (Playwright) stays for now; the follow-up deletes it once (d) works.
- Risk: the #187 container and this one at the same time use up to 1.2 GB. The follow-up skips the run when MemAvailable is below about 800 MB (skipped, not failed).
- Fallback: if the measured peak does not fit, (b) is next (no server RAM), accepting that it tests CI's environment.

Sources: `wiki/decisions/0034`, `0043`, `0044`; `modules/browsing/start-browser.sh` (caps, shm); `modules/monitoring/health-checks/checks/check-app-pages.sh`; PyPI JSON https://pypi.org/pypi/playwright/1.65.3/json ; `man podman-run` (`--network`); GitHub docs on scheduled workflows being disabled: https://docs.github.com/en/enterprise-server@3.16/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows
