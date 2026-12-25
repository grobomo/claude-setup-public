# Lesson: convert UTC stamps once, in a helper that passes junk through (#2879)
Topics: comms-app

GitHub and the DB give UTC ("...Z"); the user reads Chicago time. One helper (`local_stamp`) uses `time.localtime`, so the server zone (TZ) decides CST or CDT, DST included. Anything that does not parse is returned as is, so old rows never break a page.

**Lesson:** test with a winter and a summer stamp (CST vs CDT) and set TZ in the test, or it passes only on a UTC host.
