# Lesson: a repeating watcher posts once per (card, run) pair, kept in a state file (#4512)
Topics: approval-queue gsu

A pass that runs every hour and sees "already passed" must remember what it posted. Key the memory on the card and the run, not a time window: a window repeats after it ends. Gotcha: a changed input needs no extra code if the "passed" lookup compares the exact section text.
