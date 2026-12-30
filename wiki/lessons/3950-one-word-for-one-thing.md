# Lesson: give one thing one word everywhere, and rename in two steps: read both names, then move the data (#3950)
Topics: workers testing

"pin" meant a worker kept on a card, a card kept on top in the app, and a hash pin in a steps file. The user saw "pinned to #N" in one place and a Pin button in another, and could not tell which was meant. The rename of the worker sense to "assign" touched about 40 files (tools, planner, app, tests, wiki).

What went wrong on the way: a bulk `sed`/`perl` rename of the word "pinned" also hit the card-pin label in tools/board (the test tests/test_board_list_cache.sh caught it) and the hash-pin lines in tools/README.md (found only by reading the whole diff). A word-level search-and-replace cannot tell the senses apart.

Rules: (1) after a bulk rename, read every added line of `git diff` that holds the new word, and run the suites of the files you touched; (2) a name that lives in saved data (state dirs, labels, a SQLite table, heartbeat keys) is read under both names until a one-time script moved it, so the live router never sees a half-renamed state; (3) a lint (tests/test_no_retired_assign_words.sh) with an allow list keeps the old word from coming back.

Check: `bash tests/test_no_retired_assign_words.sh` and `bash tests/test_migrate_assign_names.sh`.
