# Plan: visual QA with phone screenshots (#92)
<!-- Index: Visual QA: phone screenshots (#92) || building -->

Status: done 2026-12-09 (#92): `tests/fake-gh.py`, `take-screenshots.sh/.py` and `take-screenshots.yml` are on main; lesson recorded in wiki/lessons.md.
Decision: [0034](../decisions/0034-playwright-screenshots-in-ci.md).

## Why
Text tests read the code; they missed labels painted over a sheet
(#92). A picture shows paint order, overflow and wrapping.

## Design
- CI job (GitHub runner, not this server: too little RAM).
- Starts comms-app on 127.0.0.1 with the fake gh from the tests.
- Playwright drives the runner's preinstalled Chrome at phone size
  (390x844), light and dark: list, new issue, issue thread,
  settings, search, chat.
- PNGs are uploaded as a run artifact (kept 7 days).
- I download them (`gh run download`) and look at each one before
  replying on a UI card.

## Steps
1. Move the fake gh out of the test into `tests/fake-gh.py`.
2. `tests/take-screenshots.sh` + `.py`, workflow
   `take-screenshots.yml`.
3. Run it, view the images, add a lesson.
