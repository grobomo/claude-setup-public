# Lesson: "is the service up" must know the unit type: a healthy oneshot reads inactive (#1076)

Date: 2026-12-17. Source: #1076 (tools/write-qa-notes checks the service a Verify card names before posting its 24 h note).

Most units in modules/ are timer-driven `Type=oneshot` services: they run, exit and go back to `ActiveState=inactive`. A plain `systemctl is-active` check calls each of them "down" and would have blocked nearly every note with a false alarm.

- Read `LoadState`, `ActiveState` and `Type` in one `systemctl show UNIT -p ...` call.
- Long-running service: healthy only when `active`. Oneshot: healthy unless `failed`. Timer: `active`.
- `LoadState=not-found` is its own answer ("not installed here"), not "inactive"; try `--user` first, then the system manager.

A second trap in the same change: run-secretary.sh caps each step at 60 s. A batch step (about 27 cards x 4 gh calls) needs its own cap, or `timeout` kills it half way and the log only says "timed out". A oneshot unit has no start timeout of its own (man systemd.service, TimeoutStartSec), so a longer step cap is safe there.

Check: tests/test_write_qa_notes.py `test_oneshot_inactive_is_fine` and `test_named_service_down_alerts`.
