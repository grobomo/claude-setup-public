# How to: write the events file for phase5-measure
<!-- Index: How to: write the events file for phase5-measure (#2151) || tools/phase5-export-events, default path, event sources -->

`tools/phase5-measure` needs hub events (one JSON object per line: type, at, data). `tools/phase5-export-events` writes them. Run it before phase5-measure (or from the replies shadow timer, #2151 sibling card).

Default file: `$STATE_DIR/phase5-events.jsonl` (STATE_DIR, else `~/.local/state/claude-setup`). `PHASE5_EVENTS` overrides it, for both tools; `--events FILE` / `--out FILE` override it per call. This is the one place the path is set (`modules/phase5/events_export.py`).

Sources, one per event type:
- `msg_in{key=ID}`, `user_wait{item=iID}`: `secretary.db` table `items`, each row whose kind is in `USER_KINDS` (issue, comment, edit, chat, sketch; the user wrote to us), at `created`; `user_done{item=iID}` at `closed_at` (#2254, decision 0181). System kinds (alert, review, reminder, ...) are skipped. `secretary-routed.log` "routed item ID" lines also give msg_in; the same key and time are kept once.
- `reply_sent{key=ID}`: `secretary.db` table `outbox`, row with `item` = ID, at `sent_at` (#2159). The ID is the same item id the routed log gives. Rows with no `item` (asks, plain comments) and unsent rows are skipped.
- `ask_wait{item=oN}`: `secretary.db` outbox row N with no `item` and an `<!-- ask:` marker, at `sent_at`.
- `ask_done{item=oN}`: the first `items` row on the same repo and issue created after that ask (the user answered). No such row: the wait stays open.
- `switch_flip`, `break_glass`, `verdict_ok`, `merged`, `task_ready`, `lease_start` and the rest of `modules/phase5/metrics.py`: hub journal entries, task `phase5-events` (entry type = event name, body = data), posted by the units with `POST /journal`.
- `manager_wait` / `manager_done` `{item=X}` (#4067, RCA 0037): the system waiting on the manager (X names the PR, flag or item; `manager_done` with the same item closes it). Only from hub journal entries (task `phase5-events`). Writers: `tools/journal-flag-waits` (item `flag-N`, #4378), `tools/journal-secretary-waits` (item `sec-ID`, open secretary items, #4579) and the merge sweep (item `pr-N`: a worker PR refused for a protected path or by the auto-review; done when it merges or leaves the open list, #4655). `modules/pain/detect-manager-wait` reads them.

The DB is opened read-only (`mode=ro`), never written. Path: `--db FILE`, else `$SECRETARY_DB`, else `STATE/secretary.db`. No DB: those events are skipped.

- `ask_wait` / `ask_done` `{item=pN-T}`: cards in the board column "Pending approval" (#2168). Nothing kept enter and leave times (board-snapshot.txt has only the current column, board-prior.json only the pre-focus column), so `modules/phase5/pending_moves.py` appends `{card, column, move, at}` to `STATE/pending-moves.jsonl` when the snapshot changes (tools/board `snapshot_set` and the wake script's full list; no extra GitHub call). Enter = wait, leave = done (N = card, T = enter time, so a second wait gets its own key). `--moves FILE` overrides the path. Waits in "Waiting on user" come from the ask row above. Moves made before the log existed are not seen. Asks and approvals are the system waiting on the user, so they are not in the user_age target (#2254).

Timer: none since #2641. The export is the clock job `modules/clock/user-jobs-fast.d/phase5-export-events` (every 5 min, same env file as the shadow tick for the hub socket); it runs once the cleanups clock runs.

Re-running is safe: the old file is merged with the new rows, each distinct line kept once, sorted by time, written atomically.

Check: `tools/phase5-export-events` prints "FILE: N events"; `tools/phase5-measure --targets` then runs with no flags.

No root needed.
