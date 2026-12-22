# Lesson: receive-backup tests fail on a host above 80% disk; set RECEIVE_DISK_MAX_PCT (#2070)
Topics: testing

Test_receive_backup.py clears RECEIVE_FAKE_DISK_PCT, so on a worker host at 82% disk all 18 tests fail with "disk 82% >= 80%" before any change. Run them with RECEIVE_DISK_MAX_PCT=99 (test_disk_full then fails by design). Check main first to tell your failures from the host's.
