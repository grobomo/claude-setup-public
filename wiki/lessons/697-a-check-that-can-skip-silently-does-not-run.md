# Lesson: a check that can skip silently is a check that does not run (#697)

The comms-app browser check (#670) exited 3 ("skipped") when the account had no image or no Playwright venv. Setup was a manual `--setup` step in a howto that nothing ran, so on claude4 the fix runs for PRs 441, 396 and 465 pushed without the check: the skip line was correct, but nobody acts on it in an unattended loop. The fix was to make the missing setup the tool's own job: a normal run loads the image and installs the venv once (under a flock, so parallel runs do not both load), prints one "setup: ..." line, then checks. "Skipped" is now left for cases setup cannot fix (no tar, pip fails, lock held, low RAM).

Also: the old tests for `--setup` ran a real `pip install` over the network; a fake python that writes a fake `bin/pip` made them offline and let the test force a pip failure.

Check: for every "skipped" exit of a check, ask "can the tool fix this itself?". If yes, do it and print one line; keep the skip only for what needs a human (or the manager), and count skips where someone sees them.
