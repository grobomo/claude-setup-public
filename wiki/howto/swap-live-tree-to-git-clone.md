# Swap the live tree for a git clone (#288)
<!-- Index: Swap the live tree for a git clone || tools/swap-live-tree: clone, test, pause timers, swap, rollback (#288) -->

Plan step 4b of [workers-do-all-work.md](../plans/workers-do-all-work.md), decision [0052](../decisions/0052-workers-have-full-control.md). Tool: `tools/swap-live-tree`. Needs 4a (tools/ship retired).

## Why

The live folder (the one the user timers run from) is a plain copy, so a merged PR reaches it only by hand. A git clone lets step 4c deploy with `git pull --ff-only` and roll back with git.

## Run it

Set `REMOTE` (clone URL of the repo) first. Three modes:

- no argument: dry run. Prints what would be paused and which long-running services need a restart. Changes nothing.
- `--apply`: clone to `~/claude-setup-live`, list untracked and differing files, copy untracked ones in, run the tests in the clone, stop the active timers whose service runs from the live tree, swap the folders, start the timers again.
- `--rollback`: put the newest `claude-setup.old-STAMP` back; the clone is kept as `.undone-STAMP`.

## What it refuses (nothing moved, nothing paused)

- the clone folder already exists, or live is already a git clone
- a live file differs from main (an edit never merged): merge it by PR, or `ALLOW_DIFF=1` (the old tree keeps it)
- the tests fail in the clone
- a timer's service is running right now: retry later

## After

Long-running services (for example the todo app) keep the old files open: restart them by hand; the tool lists them. Keep the old tree until a day of timers has run clean, then delete it.

Test: `bash tests/test_swap_live_tree.sh` (fake remote, fake systemctl; no live service is touched).
