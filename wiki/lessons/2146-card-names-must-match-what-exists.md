# Lesson: check a card's file list against the repo before coding (#2146)
Topics: deploy-and-services workers

The card said to install the deadman and preflight units as system units. They are VPS user units (`%h` paths), and ship-backup has no unit: the tick runs it as a job. Reading the units and the clock drop-in first showed the real main-host install is the clock jobs drop-in plus pinned scripts. Say the deviation in the PR.

Also: a new `gsu-file` DEST needs a `file-prefix` line in `wiki/queue/allowlist.txt` (one per folder, not recursive) and the installer's own path as a plain line, or `tests/test_approval_queue.sh` test 31 fails.
