# Job: Assign button (assign-button)
<!-- Index: Job assign-button || Assign button for assigning a worker to a card (#3950) -->

Status: part built. This is a feature, not a clock job: it has no job file, so `tests/test_job_pages_exist.sh` does not need it.

- What exists: assigning one worker to one card on the user's word (`tools/assign-worker WORKER CARD`, decision 0236; formerly pin-worker, retired-ok), and the comms app chip "assigned to #N" on an assigned worker's Now card (#3949).
- Planned (#3950, branch `claude5/3950-assign-rename`, PR 3603): one word, Assign, in the app and the tools for the same thing; see its lesson `wiki/lessons/3950-one-word-for-one-thing.md` once merged.
- Reads/writes: the assignment file per worker (`STATE/ASSIGN/WORKER`; the old `STATE/PIN/WORKER` is still read, retired-ok), read by `tools/route-cards-to-workers`. An assignment to a different card saves the old card in `STATE/ASSIGN-SAVED/WORKER`, which the router never reads (#4154, RCA 0057). Log: the router tick log; each `assign-worker` call adds one line to `claude-work.log` naming the old and new card.
- Turn off: `tools/assign-worker --clear WORKER` restores a saved assignment ("WORKER: restored, assigned to #N"), else unassigns ("WORKER: unassigned"); `tools/assign-worker --clear --drop` removes every assignment and every saved one (#4154).
- Card: #3950.
