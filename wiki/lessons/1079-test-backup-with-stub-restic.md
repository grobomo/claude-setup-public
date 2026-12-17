# Lesson: test a wrapper around a missing tool with a stub, and keep the real-tool test as a loud skip (#1079)

restic is not installed on the worker host, so the real backup/restore round trip cannot run here. A stub `restic` on `$RESTIC` checks what the wrapper controls (paths, excludes, config handling, log line, exit code); the real round trip prints a "skip" line and runs where restic exists. Say in the PR which half ran. Read the config as plain KEY=VALUE text, never `source` it.
