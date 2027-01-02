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

## Community research (Reddit, r/sysadmin; community opinion, not docs)
Thread: a Citrix app showed green monitors while it was unusable for 90 min; 3 threads read, only 1 on topic (others: career post, patching). Ideas from one thread, so weak evidence:
- Check the transaction (login, open a record, save, verify), not components. Matches "open each area in the real browser".
- Alert only after a retry 60-90 s later or 2 failures in a row (3 comments agree). Adopt in part 3: a finding needs 2 failing runs, or a same-run retry.
- Run the probe from where real users are, not the server. Part 2 runs on the host; noted as a limit.
- Use a flagged test account, low privilege, purge its data. Adopt: the watchdog uses a test account only.
- Prefer stable selectors (ids) over image matching. Adopt: part 2 uses DOM ids.
- Tools named (Robotmk/Checkmk, AskUI): unvetted, one comment pair from AskUI looks promotional. Not used; rule 6 review needed first.

## Research not done yet (#4830)
The card also asks for Stack Exchange and a "synthetic browser monitoring github" search. Not done in #4286; this worker could not run them here. Do both before part 2 (the runner) picks a browser tool, and rule 6 review any project found. This card stays open for parts 2 and 3.
