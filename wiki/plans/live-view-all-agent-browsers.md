# Plan: live view of every agent's browser (#3854)
<!-- Index: Live view of all agent browsers (#3854) || phase 1 built (#3918) -->

Status: phase 1 (helper) built in #3918. Builds on [browser-live-view.md](browser-live-view.md) (one browser, one frame).

## Goal
The user sees a live, view-only picture of any browser an agent uses, on the phone, and can switch between agents. Phone width: see wiki/ux-principles.md.

## Design
Each browsing run calls `live_session.start(agent, card)` (modules/browsing/live_session.py). That makes one folder per session under the state dir with `meta.json` (agent, card, start time, ended) and `live.jpg`, written atomically so a reader never sees half a file. `end()` marks the session ended, also at exit. A reader needs only the folders: no server state, no input path, so view-only by construction.

## Phases
1. Helper: live_session.py and its test (#3918).
2. Launchers call the helper and write frames: tools/run-app-flow, tools/snap-live-app, modules/console-runner/pw_driver.py, the ux-walker role agent, take-app-page-shots.py, capture-pages-over-cdp.py. One card each.
3. `/live` list and switcher in comms-app: sessions newest first, active ones marked, phone width, view-only; with exactly one active session `/live` opens it directly. Waits for the open comms-app PR (#3912) to merge.

## Not in scope
Login taps (see browser-live-view.md). Cleaning old session folders (add in phase 3 if the list grows).
