# Lesson: in a root installer, refuse a symlinked unit path before both install and undo, since rm and mv follow intent, not the link owner (#3301)
Topics: security systemd

A root script that writes or removes files under /etc/systemd/system must check `[ -L path ]` first in both modes. The symlink check sits before the --undo branch in modules/runner/install-runner-units-root.sh, so the undo path is also guarded. Write via `mktemp` in the same folder plus `mv`, so a unit is never half-written.
