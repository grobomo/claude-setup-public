# Lesson: receive-backup tests fail on a host above 80% disk; set RECEIVE_DISK_MAX_PCT (#2070)
Topics: testing

Test_receive_backup.py, test_ship_backup.py and test_ssh_forced_command.sh do not fake the disk, so on a worker host at 82% disk they fail with "disk 82% >= 80%" before any change. Run them with RECEIVE_DISK_MAX_PCT=99 (test_disk_full then fails by design). They stay unchanged (#2108): pinning the disk in them is its own card. Check main first to tell your failures from the host's.
