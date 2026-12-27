# Lesson: before calling a fix broken, check that the failing run used input made after the fix (#3357)
Topics: workers testing

The 17:47 planner tick timed out after 900 s. The feed cap (#3357) had merged at 17:37, so it looked like the cap did not work. But that tick's feed file was 619119 bytes and was written at 17:32, before the merge. The next tick (18:01) got a 123972-byte feed and posted in about 7 minutes.

- Compare the input file's time (`stat -c '%y %s' FILE`) with the fix's merge commit time (`git log -1 --format=%ci SHA`).
- Input older than the fix: wait for one more run before you file a card.

Check: a "fix failed" card quotes an input time later than the fix's merge time.
