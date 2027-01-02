# Lesson: a cap on relayed text needs a word-end cut, a marker and a test over the cap (#4539)
Topics: testing

clean() sliced worker text at the cap, so a message ended mid-word with no sign it was cut, and no test ever fed it more than the cap. Check: grep for `[:limit]`-style slices on text people read, and add a case one char over the cap.
