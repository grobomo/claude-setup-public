# Job: Assign button (assign-button)
<!-- Index: Job assign-button || Assign button for pinning a worker to a card (#3950) -->

Status: part built. This is a feature, not a clock job: it has no job file, so `tests/test_job_pages_exist.sh` does not need it.

- What exists: pinning one worker to one card on the user's word (`tools/pin-worker WORKER CARD`, decision 0236), and the comms app chip "assigned to #N" on a pinned worker's Now card (#3949).
- Planned (#3950, branch `claude5/3950-assign-rename`, no PR yet): one word, Assign, in the app and the tools for the same thing; see its lesson `wiki/lessons/3950-one-word-for-one-thing.md` once merged.
- Reads/writes: the pin file per worker (`STATE/PIN/WORKER`), read by `tools/route-cards-to-workers`. A pin over a different card saves the old card in `STATE/PIN-SAVED/WORKER`, which the router never reads (#4154, RCA 0057). Log: the router tick log; each `pin-worker` call adds one line to `claude-work.log` naming the old and new card.
- Turn off: `tools/pin-worker --clear WORKER` restores a saved pin ("WORKER: restored pin #N"), else unpins; `tools/pin-worker --clear --drop` removes every pin and every saved pin (#4154).
- Card: #3950.
