# Lesson: log each slow call's wall time before guessing why it times out (#2751)
Topics: workers deploy-and-services

The shadow tick journal showed 19 "claude timeout after" lines, yet 13 hand-run drafts all ended by 40 s. No time was logged per call, so the gap (tick vs hand, CPU load ~3.5) could not be measured. `tools/draft-shadow-reply` now prints "draft time N s ok|timeout|exit C" on stderr, and `shadow_tick` copies it to the journal as "item-N draft time ...". Cause is not yet found (no login here to compare the same call in the tick, see lesson 2718), so the default `PHASE5_DRAFT_MAX` is now 1: fewer drafts per tick, less load.

Gotcha: the tick keeps only the drafter's LAST stderr line as the failure cause, so the time line must print BEFORE the cause line.

Check: `python3 -I tests/phase5/test_draft_shadow_reply.py` and `python3 -I tests/phase5/test_shadow_tick.py`.
