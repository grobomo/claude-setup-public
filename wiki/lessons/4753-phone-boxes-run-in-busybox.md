# Lesson: a box pasted on the phone must be tested in busybox sh, not only bash (#4753)
Topics: testing shell-and-scripts

The step 8 and 9 boxes of customer-backup.md are pasted into iSH (busybox sh), but tests/test_customer_backup_rebuild.sh ran them with bash, so a bash-only array in a box passed it. tests/test_customer_backup_ish.sh runs the same boxes as `sh` inside the Alpine image pinned in tools/run-quickstart-ish-steps (read from that file, not copied) and skips with one line when podman or the image cannot run programs.

Check: `PAGE=copy.md bash tests/test_customer_backup_ish.sh` fails on a copy whose step 9 box has `x=(a b)` while the bash test still passes.
