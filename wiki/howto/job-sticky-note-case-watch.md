# Job: sticky-note-case-watch
<!-- Index: Job sticky-note-case-watch || answers a sticky note from its linked case, once (#4017) -->

Status: built in PR #3618 (card #4017); check that PR is merged. Code: `modules/clock/user-jobs.d/sticky-note-case-watch` (calls `modules/comms-app/note_case_watch.py`).

- What it does: each open note linked to a case gets the first human comment on that case newer than the note as its answer, posted once. Unlinked notes wait; answered notes are never posted again.
- When: every 15 min (every clock tick), clock user job, timeout 60 s, 15 s per `gh` call.
- Reads: the notes chain in the state dir, `gh issue view CASE --json comments`. Writes: the answer into the notes chain.
- Log: one line per answer in the cleanups journal; with `NOTE_POST_CMD` set, that command is called instead (hook for a later chat post).
- Turn off: remove the manifest and script from `modules/clock/user-jobs.d` in a reviewed PR.
- Card: #4017 (part of #1728).
