# Lesson: a tool reads a server's defaults from the server, not a copy (#882)

snap-live-app dialled 127.0.0.1:8080, a literal copied from an assumption. serve-comms-app.py binds the WireGuard address by default, so the snap got ERR_CONNECTION_REFUSED. The fix reads the BIND/PORT defaults from serve-comms-app.py itself (as text, since importing would start the server), so the two cannot drift.

**Lesson:** when a client must reach a server, take the address and port from the server's own defaults (or its config), never a second hard-coded copy. Test that the client default equals the server default, and mutate the client back to the literal to see the test fail.

**Check:** `python3 -I modules/comms-app/tests/test_snap_live_app.py` (T8a).
