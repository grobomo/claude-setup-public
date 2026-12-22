# How to: write the events file for phase5-measure
<!-- Index: How to: write the events file for phase5-measure (#2151) || tools/phase5-export-events, default path, event sources -->

`tools/phase5-measure` needs hub events (one JSON object per line: type, at, data). `tools/phase5-export-events` writes them. Run it before phase5-measure (or from the replies shadow timer, #2151 sibling card).

Default file: `$STATE_DIR/phase5-events.jsonl` (STATE_DIR, else `~/.local/state/claude-setup`). `PHASE5_EVENTS` overrides it, for both tools; `--events FILE` / `--out FILE` override it per call. This is the one place the path is set (`modules/phase5/events_export.py`).

Sources:
- Hub journal entries, task `phase5-events`: entry type = event name, body = data. Units record `reply_sent`, `user_wait`, `user_done`, `switch_flip`, `break_glass` and the rest of the list in `modules/phase5/metrics.py` with `POST /journal`.
- `secretary-routed.log` (next to the secretary DB): every "routed item ID" line becomes `msg_in{key=ID}`.

Re-running is safe: the old file is merged with the new rows, each distinct line kept once, sorted by time, written atomically.

Check: `tools/phase5-export-events` prints "FILE: N events"; `tools/phase5-measure --targets` then runs with no flags.

Open: nothing yet RECORDS the journal events (reply_sent, user_wait, ...) except what units already post; wiring those emitters is the next step. No root needed.
