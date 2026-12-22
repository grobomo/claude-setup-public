# How to run the replies shadow draft writer
<!-- Index: Run the replies shadow draft writer (#2158) || PHASE5_DRAFT_CMD, cost rule -->

The shadow tick (#2150, timer from modules/phase5/install-shadow-timer.sh) compares old replies with drafts. Without a draft writer every item shows `missing` and the 90% `match` gate in wiki/plans/rebuild-phase-5.md can not pass.

## Setup

Add to the timer's env file `~/.config/claude-vps/phase5-shadow.env`:

Two lines: `PHASE5_DRAFT_CMD` = the full path of `tools/draft-shadow-reply` in the deployed clone, and `PHASE5_DRAFT_MAX=3`.

`tools/draft-shadow-reply`: item text on stdin, one draft on stdout, exit 0. Any failure: no stdout, exit 1. It runs one `claude -p` with the flags read from modules/runner/roles/secretary.json. The prompt says draft only: no gh, no secretary or board writes.

## Cost rule (lesson 1808)

- At most PHASE5_DRAFT_MAX claude runs per tick (default 3). A failed run counts.
- An item whose draft failed is tried at most twice in total. The count is in `OUTBOX.draft-tries.json`, next to the shadow outbox. Delete that file to give failed items new tries.
- An item that has a draft is never drafted again.

Check: `journalctl --user -u phase5-shadow-tick` shows the tick line; the ledger `missing` rows should fall.
