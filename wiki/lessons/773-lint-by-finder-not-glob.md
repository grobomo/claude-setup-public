# Lesson: lint files found by a finder, never by a fixed glob (#773)

CI had about 46 shellcheck steps, each with its own globs. Every new file outside a glob was silently never linted: on 2026-12-16, 137 of 354 shell files (39%) were in no step, and they held 1 error and 35 warnings. The new lint step `tools/shellcheck-all-shell-files` finds files with `git ls-files` plus a shebang test, so a new file is covered the day it lands. The new tool proved it at once: its own header comment failed the lint, and no glob would have caught that.

Two gotchas found on the way:
- A comment that starts with `# shellcheck` followed by a word (`# shellcheck-all-shell-files: ...`, `# shellcheck on PATH ...`) is parsed as a directive and fails with SC1073. Start such comments with another word.
- One shellcheck call on 354 files held about 340 MB. On a small, loaded server that pushes it into swap (6+ minutes). Batches (`xargs -n 25`) keep memory small and give the same result.

Check: `tools/shellcheck-all-shell-files --list | wc -l` matches the number of shell files, and `tools/shellcheck-all-shell-files` ends with "ok:".
