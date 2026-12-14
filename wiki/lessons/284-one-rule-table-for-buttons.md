# Lesson: put a rule in one pure module that every caller imports (#284)

The answer buttons were decided in three places: the app's `pending_ask`, a hardcoded "Good, close it" in the app's JavaScript for Verify cards, and by hand in every comment script (#264 showed a stale one). Now `modules/comms-app/ask_rules.py` holds one ordered table (question, test, none). The app calls `pick()`; `secretary say` calls `check_marker()` to refuse a marker the table cannot show.

Why it works: a pure function (bodies in, buttons out) is testable with no server, and one scan test (`tests/test_ask_rules.sh`, S1) checks every marker literal in tools/ and modules/ against it. Gotcha: the first scan regex matched across lines and "found" a whole script as one marker; match single-line markers only.

Check: `tests/test_ask_rules.sh`; break `rule_test` and N1/T1/T2 fail.
