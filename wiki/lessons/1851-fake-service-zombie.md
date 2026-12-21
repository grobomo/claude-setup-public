# Lesson: a fake "systemctl" that checks a pid with kill(pid, 0) is fooled by zombies; read the state in /proc/PID/stat (#1851)
Topics: testing restore

The main-takeback scenario starts real hub processes from the driver, and later "stops" them through a fake service command. A stopped child of the driver stays a zombie until reaped, and `os.kill(pid, 0)` still succeeds on a zombie. So the fake "start" thought the hub was still running and did nothing, and the resumed hub was never up. The fix: treat state `Z` in `/proc/PID/stat` as dead. Also end pid files with a newline, or `cat *.pid` glues two pids into one number.
