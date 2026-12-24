# Lesson: editing a tool that a .steps file pins also needs the new sha256 (#2765)
Topics: testing
<!-- Index: Lesson: a pinned tool edit needs the .steps hash updated || #2765 -->

`tools/run-local-tests` fails `test_steps_pins_current.sh` when a file named in a `wiki/queue/*.steps` `gsu-file` line changes. Fix: `sha256sum FILE` and replace the pin in that line, in the same commit.
