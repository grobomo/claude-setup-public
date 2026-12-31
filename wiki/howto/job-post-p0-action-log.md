# Job: post-p0-action-log
<!-- Index: Job post-p0-action-log || posts the manager's logged P0 actions as one comment on the P0 log card (#4498) -->

- Does: runs `tools/log-p0-action --post`; rows added by `tools/log-p0-action SAW DID WHY KEY` and not yet posted go out as ONE comment on the card named in config/p0-log-card.
- When: every 15 min, from the 1-minute lane (a 10 s launcher starts a detached unit, 60 s cap); no comment when there are no new rows.
- Reads/writes: reads and writes p0-actions.tsv and p0-actions.posted in the state directory; posts through tools/secretary say.
- Log: its output line in the cleanups log; a failed post leaves the posted count alone, so the rows go out next tick.
- Turn off: delete modules/clock/user-jobs-fast.d/post-p0-action-log.json to stop it.
