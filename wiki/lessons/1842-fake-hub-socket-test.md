# Lesson: test a hub reader with a tiny fake unix-socket hub, not the stub (#1842)
Topics: testing

A 20-line http.server on a UnixStreamServer lets a test seed any /status value (stale tick, missing field) that the stub only reaches by advancing its clock. **Lesson:** seed the exact field you assert on; keep one real-server test for the route wiring.
