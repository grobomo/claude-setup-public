# Lesson: hooks read the command text, not the shell's expansion; write repo names in full (#578)

The merge guard refused `gh pr merge 383 --repo $R` although `R` was set. A PreToolUse hook sees the command as text before the shell runs it, so the guard passed the literal `$R` to `gh pr view -R`, gh failed, and the guard denied the merge (it fails closed: anything it cannot check is refused). Shell variables are fine for commands the user types on the phone; in commands a guard must check, write the value out (`--repo OWNER/NAME`).

Check: `gh pr merge N --repo $R` is denied with "gh pr view failed"; the same command with the repo written out passes the guard.

Source: modules/claude/continuous-work/guard-protected-merge.py, `merges()` takes the token after `--repo` as is and `check()` passes it to `gh pr view -R`; the denial was seen live while merging PR 383 (2026-12-15).
