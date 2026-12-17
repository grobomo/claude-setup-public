# Lesson: before renaming a root path, make every reader ask one helper for it (#1094)

Three readers (session facts, watch-gsu-runs, audit post) each hard-coded the old log dir. `gsu-path log` now prints the new dir if it exists, else the old one, so the later rename needs no reader edit and either order of events works.

Test the helper on old-only and new-only trees with a prefix env var (`GSU_PATH_PREFIX`), never on the real /var/log.

Check: `GSU_PATH_PREFIX=/tmp/x sh modules/claude/sudo-window/gsu-path log`.
