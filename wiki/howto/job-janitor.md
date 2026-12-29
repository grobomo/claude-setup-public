# Job: janitor
<!-- Index: Job janitor || old files to purgatory after 30 d, deleted after 60 d only if backed up (#3975) -->

Status: built in PR #3580 (card #3975); check that PR is merged. Code: `modules/monitoring/janitor/run-janitor.py`; its README and decision 0270 are the detail.

- What it does: a file unused for 30 days in a root listed in `janitor-roots.conf` moves to a purgatory dir; a purgatory file older than 60 days is deleted only if git or restic holds it and the delete flag file exists. A file named in a repo file or a user unit stays. Symlinks are refused.
- When: daily, as the `janitor` job of `modules/monitoring/cleanups/run-cleanups.sh` (no own timer).
- Reads: the allow-listed roots, the repo, `restic find`. Writes: the purgatory dir and `~/.local/state/claude-setup/janitor/log.jsonl` (one JSON line per move, skip, restore or delete).
- Log: that `log.jsonl`; undo one move with `run-janitor.py restore PATH`.
- Turn off: deletes are off until the flag file `~/.config/claude-setup/janitor-delete.enabled` exists (turning it on is a Pending-approval step). To stop the moves, remove the `janitor` line from run-cleanups.sh in a reviewed PR.
- Card: #3975 (part of #1728).
