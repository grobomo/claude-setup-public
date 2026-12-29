# Job: free-specced-manager-cards
<!-- Index: Job free-specced-manager-cards || hourly: hands specced manager-label cards to a worker (#4110) -->

Status: built in PR #3691 (card #4110); check that PR is merged. Code: `modules/clock/user-jobs.d/free-specced-manager-cards`; test: `tests/test_clock_job_free_specced_manager_cards.sh`.

- What it does: lists open cards with the `manager` label; a card with a `Plan:` line and no gsu, sudo, deploy, secret or token word, and not given back by the router, is relabelled to a worker with `tools/route-act`. At most 10 a run.
- When: every 4th clock tick (about hourly), as a user clock job.
- Reads: the open manager-label cards (gh). Writes: card labels via route-act.
- Log: the clock job output in the journal and master log. `--dry-run` only prints the picks.
- Turn off: remove `free-specced-manager-cards.json` from `modules/clock/user-jobs.d` in a reviewed PR.
- Card: #4110.
