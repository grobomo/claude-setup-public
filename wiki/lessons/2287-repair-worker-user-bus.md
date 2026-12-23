# Lesson: a worker heals its own user manager at the start of each run (Reexecute over its bus, no root); "the bus answers" does not mean systemctl --user works (#2287)
Topics: workers deploy-and-services shell-and-scripts

- What: tools/route-start's worker start script now runs tools/heal-user-manager as the worker, before the user-units install and claude. The first version of this card (a root script restarting dbus-broker when `busctl --user status` refused) was wrong: on the live accounts busctl answered while `systemctl --user` said "Connection refused", so it would have printed ok and changed nothing.
- Why: the failure is a replaced /run/user/UID/systemd/private socket (lesson 41), not a dead bus. Reexecute over the still-working bus rebinds the socket and keeps running units; the account can do it itself.
- Cause found (2026-12-22 11:24 local, claude2): the first draft of tests/test_install_pain_restarts_timer.sh (#2170) ran `systemd-analyze verify --user` without `XDG_RUNTIME_DIR=`; the guard test_no_unsafe_user_verify.sh only caught it at pre-push, after the test had already run locally.
- Check: tests/test_route_start_heal_2287.sh (stub systemctl refuses, bus answers -> one Reexecute, before claude).
- Pattern: probe the thing that failed (systemctl), not a neighbour (the bus).
