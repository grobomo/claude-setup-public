# Lesson: every board call from the app needs GH_LIMIT_DIR and BOARD_STALE_OK, and a failure must log (#3262)
Topics: comms-app board

Without them `board list` took 37 s against a 20 s timeout, and the silent failure left Verify, Parked and Done copy stale. Build the env in one helper (board_env) and print a <4> WARNING line for every failed call. **Lesson:** a swallowed exception turns a slow call into stale data nobody sees.
