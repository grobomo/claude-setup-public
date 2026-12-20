# Lesson: Restart=on-failure does not restart after SIGTERM, use Restart=always (#1615)
Topics: comms-app systemd

On 2026-12-19 the comms app got SIGTERM under memory pressure and stayed down 67 min. systemd.service(5): a clean exit (SIGTERM included) is not a failure, so `Restart=on-failure` skips it. `Restart=always` restarts it; `systemctl stop` still stops it.

**Lesson:** for a long-running service that must stay up, use `Restart=always`. `tests/test_service_restart_guard.sh` now fails any non-oneshot unit without it.
