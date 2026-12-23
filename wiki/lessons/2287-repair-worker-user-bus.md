# Lesson: to repair a user's broken D-Bus as root, run systemctl --user as that user (runuser + XDG_RUNTIME_DIR), not through -M USER@, because -M needs the bus you are repairing (#2287)
Topics: workers deploy-and-services shell-and-scripts

- What: modules/workers/repair-worker-user-bus.sh restarts dbus-broker.service only for an account whose `busctl --user status` refuses.
- Why: `systemctl -M USER@ --user` and `systemd-run --machine=USER@ --user` reach the user manager over the user's bus; when that bus refuses they fail too. Run as the user, `systemctl --user` can fall back to the manager's private socket in /run/user/UID/systemd (a guess from systemd behaviour, unverified here: workers have no root; the run's "repaired" or "still-failing" line settles it).
- Check: the gsu run prints one line per account: ok / repaired / still-failing.
- Pattern: ask, act only on a failure, ask again; the test stubs the runner and asserts which accounts got a restart.
