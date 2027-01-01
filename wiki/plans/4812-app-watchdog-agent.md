# Plan: app watchdog agent (#4812, part of #1728)
<!-- Index: Plan: app watchdog agent (#4812) || map of app areas, resume cursor, 6 h slices; map and cursor built -->

Status: part 1 built (map, generator, cursor). Source: the user, 2026-12-31 21:54 CST: the todo app was unresponsive; build an agent that clicks through the app in a real browser, a little at a time. Fits [scheduled-chore-agents](scheduled-chore-agents.md) (dl-8c384ae2).

## Map format
`modules/comms-app/app-map.json`: `{"areas": [...]}` sorted by id. An area has `id`, `path`, `kind` (page, api, asset, wiki, flow) and `source` (route or extra). `tools/build-app-map.py` makes it from two inputs: every GET route in do_GET of serve-comms-app.py (so a new route joins by itself) and `modules/comms-app/app-map-extra.json` (flows a route scan cannot see: issue details, receptionist chat, forms, each with a `steps` text). `--check` fails when the committed map is stale; the test runs it.

## Resume cursor
`tools/app-watchdog-next MAP CURSOR N` prints the next N areas and stores the id of the last one. The next run starts after it and wraps, so runs cycle the whole map. The cursor is renamed into place after the list is built: a crash repeats an area, never skips one.

## Run (part 2, not built here)
Every 6 h (clock job, 24 ticks) one agent works about 1 h: take a slice, open each area in the real browser (reuse tools/check-comms-app-browser, the worker browser of dl-19c40836), record load time, console and page errors, keep a screenshot, and file each finding with tools/board add (check open cards first, no twin). Post one report line per run.

## Split
1. This PR: map, generator, cursor, test. 2. Runner: browser step per area kind, timing and error capture, screenshot store. 3. Clock job and first live report.
