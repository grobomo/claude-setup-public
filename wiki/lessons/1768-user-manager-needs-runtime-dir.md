# Lesson: a user-unit test needs XDG_RUNTIME_DIR set by hand when the shell has no login session (#1768)
Topics: testing deploy-and-services

`systemctl --user` printed "Failed to connect to user scope bus" in a worker shell, yet the user manager was running. Exporting `XDG_RUNTIME_DIR=/run/user/UID` (and `DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus`) made it work, so `tests/clock/test_onfailure.sh` does that itself and exits 77 (skip) only when the manager is truly absent. A throwaway user timer with a failing oneshot and `OnFailure=` proved the failed-unit fires; the test removes its units in a trap.

Check: `bash tests/clock/test_onfailure.sh` prints "ok: OnFailure unit fired" and leaves nothing in `$XDG_RUNTIME_DIR/systemd/user`.
