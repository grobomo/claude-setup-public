# Lesson: read the router's saved board copy before the slow board call (#3810)
Topics: router

A tool that polls the board can reuse STATE_DIR/cards-json-cache.json: fresh (under 90 s) it saves the call; stale (under 600 s) it is a fallback when the call times out. Catch TimeoutExpired explicitly: it is not a RuntimeError, so it would otherwise end as a Traceback.
