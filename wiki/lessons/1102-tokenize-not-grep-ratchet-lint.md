# Lesson: to find Python calls repo-wide, walk tokens, not lines; and a ratchet lint should fail only on growth (#1102)

The sweep for plain `open(PATH, "w")` state writes started from a one-line grep. It missed calls split over lines (`open(\n os.path.join(...), "w")`) and matched docstrings and comments that only mention the pattern (lesson 1049's own docstring quotes it). Walking Python's `tokenize` stream found 5 extra sites in the files this card had already "fixed". Comments and strings are separate token types, so they drop out for free.

A sweep this big (61 sites left in 32 files after part 1) is done over several PRs. The lint is a ratchet: `tests/plain-writes-todo.txt` holds each file's current count. More than that fails (a new plain write). Fewer only prints a note: a FAIL there would turn red every open PR that removes a plain write (for example #850's login-alert fix) the moment the list merges.

Check: `bash tests/test_no_plain_state_writes.sh`. It checks its own fixtures first (a multi-line call caught, a docstring ignored), then the repo.
