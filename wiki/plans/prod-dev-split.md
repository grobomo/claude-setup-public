# Plan: prod/dev split, phase 3a (#1435)

Status: planned 2026-12-18. Part of #1293 (see [versioning and releases](versioning-and-releases.md), phase 3). Nothing here changes behavior before the cutover.

## 1. State table: what the comms app reads

Dev value = what a second (dev) copy would use. Names are the env vars in `modules/comms-app/serve-comms-app.py`.

| Setting | Shared/split | Dev value |
|---|---|---|
| PORT | split | other free port |
| BIND | split | loopback only |
| TLS_PORT | split | other free port |
| STATE_DIR | split | own dir (db, logs) |
| comms-app.env | split | own file |
| comms-people.env | shared | same people |
| claude-wake.env | split | own file |
| COMMS_LIVE_DIR (browser) | split | own dir |
| WIKI_HTML, WIKI_MD | shared | same wiki |
| board, GitHub (GH, BOARD) | shared | same cards |

TLS_PORT is not in serve-comms-app.py today; check the TLS front end when phase 3b sets it. Rows marked "shared" mean dev reads the real board, so dev must not write to it unless a test says so.

## 2. Live-tree consumers

About 80 files in `modules/` and `tools/` name the live tree (`~/claude-setup`). Find them with:

    grep -rlE 'claude-setup([^-]|$)' modules tools

By group (check each file when its phase starts):

| Group | Used by | Why |
|---|---|---|
| `*.service` units (all modules) | prod | systemd runs the live tree |
| comms-app serve-comms-app.py | both | `SECRETARY`, `BOARD`, `WIKI_MD` default into the live tree; dev sets env |
| install-*.sh | prod | write units for the live tree |
| gsu-run, sudo audit | prod | root-owned, never dev |
| continuous-work, role-agents | prod | workers and router run there |
| backup, config-snapshot | prod | back up the live configs |
| tests (`tests/` dirs) | both | use temp dirs; dev runs them |

## 3. PROD_URL

Checks that confirm what the user sees take the URL of the prod app:

- `tools/snap-live-app` (and `watch-verify`, which runs it): `--url`, else `SNAP_URL`, else `PROD_URL`, else the URL from comms-app.env (today's value). Unset PROD_URL = no change.
- `tools/check-comms-app-browser` runs its own throwaway copy, not the live app: no URL to set.
- `tools/run-live-checks` only runs `curl` lines written in the PR, and accepts loopback URLs: no setting needed.
- `tools/file-ux-walk-card` files a card and never opens a URL.

At cutover, set PROD_URL in the checks' environment (the units' env file); dev checks keep SNAP_URL.
