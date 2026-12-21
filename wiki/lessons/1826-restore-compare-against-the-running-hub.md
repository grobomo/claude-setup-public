# Lesson: after a restore, compare the RUNNING service to the manifest, not the file (#1826)
Topics: testing deploy-and-services

The receiver already checked the copy's last event id. restore-hub checks it again, but against what the restarted hub answers on `/events`, so a hub that migrates, truncates or opens the wrong file is caught. That also makes the compare testable: a manifest with a wrong id and a matching SHA reaches only that check.

Gotcha: the contract test suite resets the database (`/_test/reset`), so it must never run against restored data. restore-hub does read-only route checks against the contract types instead.

Check: `python3 -I tests/restore/test_restore_hub.py`; mutation: skip the compare, `test_event_id_mismatch_exits_3` fails.
