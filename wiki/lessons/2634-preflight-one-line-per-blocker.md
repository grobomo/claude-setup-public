# Lesson: a preflight prints one BLOCK line per missing thing and exits 1 (#2634)
Topics: testing

Make each check independent and testable by env overrides (state dir, unit dir, hub command). Test each line appearing and disappearing, then drop one check (tools/run-mutation) to prove the test notices. Gotcha: `2>/dev/null` on `cmd <file` does not hide the shell's own redirect error; test `-r` first.
