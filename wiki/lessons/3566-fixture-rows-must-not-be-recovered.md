# Lesson: a LOW-BUSY test fixture with all-busy tick rows is dropped by the recovery rule (#3566)
Topics: workers testing

Rows with state busy in the last 15 min make `recovered()` drop the worker, so the line never shows. Write fixture rows as idle. Check the topic name with `tools/build-wiki-topics.py --check`.
