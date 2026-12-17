# Lesson: an installer that owns two keys of a shared env file must update them in place, never rewrite the file (#1084)

Re-running install-daily-reflection.sh overwrote the env file and dropped SIGNALS_ISSUE (#780). Update only your own keys, keep other lines, write temp + mv, mode 600, and test with a pre-filled file.
