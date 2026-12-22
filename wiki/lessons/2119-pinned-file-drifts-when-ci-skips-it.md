# Lesson: a pinned file drifts when the job that checks the pin runs only on the steps folder (#2119)
Topics: testing deploy-and-services

PR 1842 (#2069) changed modules/hub/store.py and added a migration. wiki/queue/1983.steps pinned the old store.py hash, and the test for it (tests/test_queue_1983_steps.sh) runs in a CI job whose path filter has wiki/queue/** but not modules/hub/**. So the PR went green and the user's approval tap would have been refused by tools/approval-queue ("sha256 differs from the blob").

A check on a derived record (pin, hash, index) must run when EITHER side changes. The cheapest way is a lint with no path filter: tests/test_steps_pins_current.sh runs from tools/local-tests.d with an empty prefix, so the local-tests job runs it on every PR. When approval-queue sees a changed steps file, the ask hash covers the plan sha256, so a fixed pin posts a new ask by itself.

Check: change one byte of a pinned file or a pin; `bash tests/test_steps_pins_current.sh` prints both hashes and fails.
