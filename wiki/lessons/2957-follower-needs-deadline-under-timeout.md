# Lesson: a catch-up job needs its own deadline below the scheduler timeout, or one backlog turns every run into a timeout that never saves progress messages (#2957)
Topics: deploy-and-services testing

The hub follower ran every 2 min with a 20 s timeout. After a lease heartbeat storm left about 1.16 million events behind the cursor, every run was killed at 20 s and logged job.failed, never job.done. The cursor did move (it is saved after each event), but nothing said so.

- Fix: the job stops itself at FOLLOW_HUB_DEADLINE_S (15 s), prints how far it got and exits 0; the next run goes on.
- Also filter by the level rules at the source: the storm was level 0 (hub.lease), which the plan never writes to the master log.
- Check: a test with a 0 s deadline must exit 0 and keep the cursor.
