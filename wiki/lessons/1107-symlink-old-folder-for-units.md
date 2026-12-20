# Lesson: when renaming a folder that user units run from, keep a symlink until they are moved (#1107)
<!-- Index: Lesson 1107: keep the old folder as a symlink for user units -->

User systemd units (claude-watch-gsu-runs, claude-sudo-audit-post) have the checkout path in ExecStart. A plain `git mv` plus deploy would leave them pointing at a missing file. A relative symlink (old -> new, committed in git) keeps them working with no root and no installer re-run; a dated card removes it. The same symlink keeps CI paths working when a worker cannot push workflow files.

Add the old name to CODEOWNERS too: a symlink swap is a path change that the new-folder rule does not cover.

Check: `readlink modules/claude/sudo-window` prints `gsu-run`; test_gsu_wording.sh checks it.
