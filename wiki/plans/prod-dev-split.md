# Plan: prod/dev split, phase 3a (#1435)
<!-- Index: Prod/dev split, phase 3a (#1435) || state table, live-tree consumers, PROD_URL for the checks -->

Status: planned 2026-12-18. Part of #1293 (see [versioning and releases](versioning-and-releases.md), phase 3). Nothing here changes behavior before the cutover.

## 1. State table: what the comms app reads

Dev value = what a second (dev) copy would use. Names are the env vars in `modules/comms-app/serve-comms-app.py`.

```
Setting         Kind   Dev value
PORT            split  free port
BIND            split  loopback
TLS_PORT        split  free port
STATE_DIR       split  own dir
comms-app.env   split  own file
claude-wake.env split  own file
COMMS_LIVE_DIR  split  own dir
comms-people    shared same
WIKI_HTML/MD    shared same
board, GitHub   shared same
```

TLS_PORT is not in serve-comms-app.py today; check the TLS front end when phase 3b sets it. Rows marked "shared" mean dev reads the real board, so dev must not write to it unless a test says so.

## 2. Live-tree consumers

About 80 files in `modules/` and `tools/` name the live tree (`~/claude-setup`). Find them with:

    grep -rlE "claude-setup(\W|$)" \
      modules tools

By group (check each file when its phase starts):

```
Group              Used by
*.service units    prod
serve-comms-app    both (env)
install-*.sh       prod
gsu-run, audit     prod only
continuous-work    prod
role-agents        prod
backup, snapshot   prod
tests/ dirs        both (temp dirs)
```

Why: systemd units, installers, workers and backups act on the live tree, so they are prod. serve-comms-app defaults `SECRETARY`, `BOARD`, `WIKI_MD` into the live tree, so a dev copy sets them by env. Tests use temp dirs, so both can run them. gsu-run is root-owned and never dev.

## 3. PROD_URL

Checks that confirm what the user sees take the URL of the prod app:

- `tools/snap-live-app` (and `watch-verify`, which runs it): `--url`, else `SNAP_URL`, else `PROD_URL`, else the URL from comms-app.env (today's value). Unset PROD_URL = no change.
- `tools/check-comms-app-browser` runs its own throwaway copy, not the live app: no URL to set.
- `tools/run-live-checks` only runs `curl` lines written in the PR, and accepts loopback URLs: no setting needed.
- `tools/file-ux-walk-card` files a card and never opens a URL.

At cutover, set PROD_URL in the checks' environment (the units' env file); dev checks keep SNAP_URL.

## Phases

No buildable steps here: PROD_URL for snap-live-app is done in this PR. The TLS front end check (phase 3b) is filed by the versioning plan.
