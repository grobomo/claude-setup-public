# Lesson: two parts that ask "is it running?" must call one helper (#3922)
Topics: deploy-and-services testing

The watchdog saw a lockless manager; the alarm tested only the lock and raised a false "down" issue. Put the test in one script (`manager-running`) and call it from both. A test run on a live host must pin the uid (`CLAUDE_UID`), or the real process counts.
