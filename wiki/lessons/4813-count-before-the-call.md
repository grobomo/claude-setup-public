# Lesson: count a slow call before you make it, clear it after (#4813)
Topics: shell-and-scripts testing

A failure counter raised after a call never sees a SIGKILL, OOM or reboot. Write it before, delete it after a good result. Test with `timeout -s KILL`. Temp files with a trap leak on KILL: use a fixed name in the state dir.
