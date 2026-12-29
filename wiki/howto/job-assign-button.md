# Job: Assign button (assign-button)
<!-- Index: Job assign-button || Assign button for pinning a worker to a card (#3950) -->

Status: part built. This is a feature, not a clock job: it has no job file, so `tests/test_job_pages_exist.sh` does not need it.

- What exists: pinning one worker to one card on the user's word (`tools/assign-worker WORKER CARD`, decision 0236; formerly pin-worker, retired-ok), and the comms app chip "assigned to #N" on a pinned worker's Now card (#3949).
- Planned (#3950, branch `claude5/3950-assign-rename`, no PR yet): one word, Assign, in the app and the tools for the same thing; see its lesson `wiki/lessons/3950-one-word-for-one-thing.md` once merged.
- Reads/writes: the pin file per worker, read by `tools/route-cards-to-workers`. Log: the router tick log.
- Turn off: unassign with `tools/assign-worker` (see its usage line).
- Card: #3950.
