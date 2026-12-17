# Lesson: a "read-only" command allowlist must check each command's write flags, e.g. `git log --output=FILE` writes a file (#1156)

The auditor (#1156) had to be read-only. The first idea was to allow `Bash(git log:*)`. But `git log` has `--output=FILE` (git-log(1), "--output=<file>: Output to a specific file instead of stdout"), so an allowed prefix still lets the session write anywhere the user can. Same for the folder: `--add-dir ~/.claude` would have exposed the credentials file to Read. The fix: run the risky reads in the script and hand the session the results (input.md), copy only the files it needs, and allow only commands with no write option (`gh issue view`, `gh pr view`).

Check: for each allowed command prefix, grep its man page or `--help` for output, file or write options before allowing it.
