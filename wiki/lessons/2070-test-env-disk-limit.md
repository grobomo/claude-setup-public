# Lesson: receive-backup tests pin the disk with RECEIVE_FAKE_DISK_PCT=1 so a full host cannot fail them (#2070)
Topics: testing

Receive-backup refuses a write at 80% disk or more. On a worker host at 82% disk the restore tests would fail with "disk 82% >= 80%" before any change. So test_receive_backup.py, test_ship_backup.py and test_ssh_forced_command.sh pin RECEIVE_FAKE_DISK_PCT=1 (the same idea as RESTORE_FAKE_DISK_PCT in test_restore_hub.py, #2102). test_disk_full sets its own RECEIVE_FAKE_DISK_PCT=80 and still passes. A new test that runs receive-backup must set the pin too (#2108).
