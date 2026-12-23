# Lesson: a "newest result" sensor must pick the newest finished item, not the newest item (#2288)
Topics: testing

The main_red sensor first looked like "is the first run red?". gh run list puts in-progress runs first, and their conclusion is empty, so that check would hide a red main every time a new run starts. Filter on status completed, then take the newest by createdAt. The test test_in_progress_ignored pins it.
