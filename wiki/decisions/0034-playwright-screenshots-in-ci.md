# 0034: Playwright for screenshots, in CI only
<!-- Index: 0034: Playwright screenshots in CI only -->

Status: accepted 2026-12-09. Plan: [visual QA](../plans/visual-qa-screenshots.md).

## Context
The user asked for visual QA (#92) and approved the plan ("yes").
This server has too little RAM for a browser.

## Options
1. `chrome --headless --screenshot`: no new software, but it cannot
   click (no open sheets) or switch dark mode.
2. Playwright for Python, using the runner's preinstalled Chrome.
3. Puppeteer (Node): same power, adds an npm dependency tree.

## Choice
Option 2, pinned: playwright 1.65.3 and greenlet 3.5.6 by sha256
(`pip --require-hashes`). `channel="chrome"`: no browser download.

## Review (global rule 6)
- Source: Microsoft, github.com/microsoft/playwright-python, on PyPI
  since 2020 (first release 1.10.0 listed), active (1.65.3 on
  2026-12-01, 8 days old: past the 7-day cooldown).
- Dependencies: only greenlet (requires_dist from PyPI JSON).
- Advisories: none for either in OSV (api.osv.dev, 2026-12-09).
- Permissions: runs only in CI with `contents: read`, no secrets,
  app bound to 127.0.0.1 with fake data.
- Chrome 158 on ubuntu-24.04: actions/runner-images
  Ubuntu2404-Readme.md.
