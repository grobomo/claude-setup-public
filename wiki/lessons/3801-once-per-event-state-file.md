# Lesson: post a note once per event with a keyed state file, and mutate that check (#3801)
Topics: workers testing

A router tick runs every minute, so any "when X happens, comment" step repeats unless it remembers. Key the memory by card and event, write it only on a real (non-dry) run, and test with a repeat run. Check: drop the `if key in mem` line with tools/run-mutation; the repeat cases must fail.
