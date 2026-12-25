# Lesson: a tool that gains a master-log call must get MASTER_LOG_DIR in its OLD test too (#2909)
Topics: testing shell-and-scripts
<!-- Index: Lesson 2909: isolate master-log in old tests || a new emitter would write the real log from existing tests -->

Adding a best-effort `master-log add` to log-memory-hogs made its existing test (#896) write into the real master log, because the default writer path is the real state dir. Set `MASTER_LOG_DIR` to a temp dir in every existing test of a tool that gains an emitter, not only in the new test.
