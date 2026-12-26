# Lesson: when two guards share one exit code, assert the message, or one guard can vanish unseen (#3293)
Topics: testing

install-runner-units.sh refuses a symlinked OUT_DIR with exit 2. The test checked only the exit code. A mutation that deleted the symlink check still passed: `stat -c %A` on a link reads `lrwxrwxrwx`, so the group/world-writable check refused it too, with the same exit 2.

Fix: each refuse case in the test names the reason it expects (symlink, writable, odd characters). Now the symlink mutation is caught.

How to apply: for any guard chain with a shared exit code, a mutation per guard shows which ones the test really covers; then assert the reason text.
