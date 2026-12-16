# Lesson: a browser fixture must not assume the shared fake data's size (#643)

The new "#643" browser check timed out in CI on `wait_for_selector("#nowl .cb[data-w=claude5]")`. Its list fixture took `d[:5]` from the real fake list and zipped it with 5 workers. The base fake board (tests/fake-gh.py) has only 3 open cards (#1, #2, #4; #3 is a PR); more appear only while other checks leave flag files (GH_NEW, GH_MANY). So zip() made 3 Now cards, the claude4/claude5 blocks had no card to attach to, and the selector never matched. Locally it never ran (no browser on the server), so CI was the first run.

Rule: when a fixture needs N rows, build N rows itself (here: copy one real row N times with distinct numbers) instead of slicing shared fake data. `zip()` silently truncates to the shorter input.

Check: run fake-gh.py with no flag files and count the open non-PR issues (3); the fixture now returns 5 rows with numbers 900-904 whatever the base list holds.
