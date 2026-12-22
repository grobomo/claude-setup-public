# How to: write the events file for phase5-measure
<!-- Index: How to: write the events file for phase5-measure (#2151) || tools/phase5-export-events, default path, event sources -->

`tools/phase5-measure` needs hub events (one JSON object per line: type, at, data). `tools/phase5-export-events` writes them. Run it before phase5-measure (or from the replies shadow timer, #2151 sibling card).

Default file: `$STATE_DIR/phase5-events.jsonl` (STATE_DIR, else `~/.local/state/claude-setup`). `PHASE5_EVENTS` overrides it, for both tools; `--events FILE` / `--out FILE` override it per call. This is the one place the path is set (`modules/phase5/events_export.py`).

Sources, one per event type:
- `msg_in{key=ID}`: `secretary-routed.log` (next to the secretary DB), every "routed item ID" line.
- `reply_sent{key=ID}`: `secretary.db` table `outbox`, row with `item` = ID, at `sent_at` (#2159). The ID is the same item id the routed log gives. Rows with no `item` (asks, plain comments) and unsent rows are skipped.
- `user_wait{item=oN}`: `secretary.db` outbox row N with no `item` and an `<!-- ask:` marker, at `sent_at`.
- `user_done{item=oN}`: the first `items` row on the same repo and issue created after that ask (the user answered). No such row: the wait stays open.
- `switch_flip`, `break_glass`, `verdict_ok`, `merged`, `task_ready`, `lease_start` and the rest of `modules/phase5/metrics.py`: hub journal entries, task `phase5-events` (entry type = event name, body = data), posted by the units with `POST /journal`.

The DB is opened read-only (`mode=ro`), never written. Path: `--db FILE`, else `$SECRETARY_DB`, else `STATE/secretary.db`. No DB: those events are skipped.

Not covered: waits in the board column "Pending approval" (only the board records them). Waits in "Waiting on user" are covered through the ask row above.

Timer: `modules/phase5/install-export-timer.sh` copies `modules/phase5/units/phase5-export-events.{service,timer}` to `~/.config/systemd/user` and enables it (every 5 min; uses the same env file as the shadow tick for the hub socket). Not installed by the card; the manager runs it once.

Re-running is safe: the old file is merged with the new rows, each distinct line kept once, sorted by time, written atomically.

Check: `tools/phase5-export-events` prints "FILE: N events"; `tools/phase5-measure --targets` then runs with no flags.

Open: the board-column waits above. No root needed.
