# 0270: janitor moves old files to a purgatory, deletes only backed-up ones
<!-- Index: 0270 janitor purgatory || 30 d move, 60 d delete if in git/restic (#3975) -->
Topics: deploy-and-services security

Status: proposed (#3975, part of #1728)

## Context
The user asked (2026-12-28) for a janitor: files older than a month go to a purgatory folder, purgatory files older than two months are deleted, with git or a backup first and everything logged for RCA.

## Options
1. A new service and timer. More units to watch; the cleanups runner already has daily jobs, a retry rule and a pain call.
2. Delete in place after 60 days. No undo window.
3. A daily job in run-cleanups.sh, explicit allow-list, purgatory on the same filesystem, deletes behind a backup check and a flag file.

## Choice
Option 3.

## Why
- One runner, one failure path (cleanups-failed). No new unit.
- Same filesystem means a move is a rename: atomic, no copy, no disk spike; `restore` is the reverse rename.
- Allow-list only, not a deny-list: a missed entry means a file is kept, never lost.
- Age in purgatory is ctime (a rename sets it), so a file gets the full 60 days after the move, whatever its old mtime.
- Delete needs a content-checked backup (git blob id, or restic path and size) plus a flag file the user creates; the first real delete is an irreversible step for Pending approval.
- Reads use O_NOATIME so a dry run does not make every file look new; `.git` is never entered (moving its objects broke the git check, found by the test).
