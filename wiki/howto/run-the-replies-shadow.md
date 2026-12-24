# How to run the replies shadow draft writer
<!-- Index: Run the replies shadow draft writer (#2158) || PHASE5_DRAFT_CMD, cost rule -->

The shadow tick (#2150, clock job modules/clock/user-jobs-fast.d/phase5-shadow-tick, #2641) compares old replies with drafts. Without a draft writer every item shows `missing` and the 90% `match` gate in wiki/plans/rebuild-phase-5.md can not pass.

## Setup

Add to the tick's env file `~/.config/claude-vps/phase5-shadow.env`:

Two lines: `PHASE5_DRAFT_CMD` = the full path of `tools/draft-shadow-reply` in the deployed clone, and `PHASE5_DRAFT_MAX=3`.

`tools/draft-shadow-reply`: item text on stdin, one draft on stdout, exit 0. Any failure: no stdout, exit 1. It runs one `claude -p` with the flags read from modules/runner/roles/secretary.json. The prompt says draft only: no gh, no secretary or board writes.

## Cost rule (lesson 1808)

- At most PHASE5_DRAFT_MAX claude runs per tick (default 3). A failed run counts.
- An item whose draft failed is tried at most twice in total. The count is in `OUTBOX.draft-tries.json`, next to the shadow outbox. Delete that file to give failed items new tries.
- The try is counted and written BEFORE the paid call, so a tick killed mid-call still counts (#2169). A successful draft ends the item, so the count does not matter then.
- Time limits: the tool stops a claude run at 200 s (`DRAFT_TIMEOUT_S`); the tick allows 210 s per call; 3 calls = 630 s; the unit's `TimeoutStartSec` is 900 s (270 s margin for the rest of the tick). tests/phase5/test_shadow_timeouts.py checks the sum.
- An item that has a draft is never drafted again.
- RAM floor: under `PHASE5_DRAFT_RAM_MB` (default 700) of MemAvailable the tick prints `draft skipped: free RAM N MB under M MB`, drafts nothing more this tick and counts no try; the item shows as `missing`.

Check: `journalctl --user -u clock-shadow-tick-run` shows the tick line; the ledger `missing` rows should fall.
