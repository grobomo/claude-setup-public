# Lesson: never hand-roll "write temp, replace"; use write_atomic, which removes the temp on failure (#1309)

Topics: workers testing
A hand-written `PATH.PID` temp plus `except OSError: pass` leaves the temp behind when the write or replace fails. `tools/atomic_write.py` cleans up on any exception. Test it by making os.replace raise and listing the dir.
