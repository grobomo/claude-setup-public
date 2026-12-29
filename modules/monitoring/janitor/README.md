# janitor: old files to a purgatory, delete later only if backed up
<!-- Index: janitor module || purgatory after 30 d, delete after 60 d if in git or restic (#3975) -->

Runs daily as the `janitor` job in `modules/monitoring/cleanups/run-cleanups.sh` (no own timer). Decision 0270.

What it does, per root in `janitor-roots.conf` (the only dirs it may touch):
1. A file unused for over 30 days (max of mtime and atime) moves to `~/.local/state/claude-setup/janitor/purgatory/ROOTNAME/RELPATH`, same filesystem only. A file whose path is named in a repo file or a systemd user unit stays.
2. A purgatory file moved in over 60 days ago is deleted only when git holds it (its blob is in the repo and `git log -- PATH` names a commit) or `restic find` lists it with the same size, AND the delete flag file exists. Otherwise it stays; the skip and its reason are logged.
3. Symlinks and anything under a symlinked dir are refused; `.git` dirs are never entered.
4. Every move, skip, restore and delete: one JSON line in `~/.local/state/claude-setup/janitor/log.jsonl` (time, action, path, size, sha256, rule, backup_ref, reason).

5. Worktrees (#4068): a `.wt*` dir directly under the repo, unused over 30 days, goes through `git worktree remove` (no --force). Skipped and logged: uncommitted or untracked changes, commits no remote has, a locked worktree. Like deletes, the removal needs `--apply` and the delete flag; otherwise only the plan is logged.

## Scratch stays separate
Claude session scratch (`clean-claude-scratch.py`, run by `run-cleanups.sh`) is not taken over: it deletes `/tmp/claude-UID` session dirs after a live-session check, and gzips transcripts and trims the pip cache. The janitor moves files on one filesystem and deletes only backed-up ones, so the two rules do not fit.

## Parts
- `run-janitor.py`: the sweep (dry run unless `--apply`) and `restore PATH`.
- `janitor-roots.conf`: the allow-list, one `NAME PATH` per line.
- `tests/`: `test_janitor_worktrees.sh` (clean, dirty, unpushed, fresh worktrees), `test_janitor.sh`, fixture tree with old, new, referenced, unbacked, symlinked files and a fake restic.

## First-time steps
1. See what it would do: `python3 -I run-janitor.py` (dry run, prints a report, logs nothing).
2. Moves start with the next daily cleanups run (`--apply`). Undo one: `python3 -I run-janitor.py restore ORIGINAL_PATH`.
3. Deletes stay off. Turning them on (`touch ~/.config/claude-setup/janitor-delete.enabled`) is an irreversible step: it waits in Pending approval, nothing turns it on by itself.

## Not yet
- The organizer's `archive/` folder (dl-d4335d0a): add a line when it exists.
- restic: not installed on the reference host; until it is, only git-held files can ever be deleted.
