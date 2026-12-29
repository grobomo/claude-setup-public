# Lesson: under exec logging, a loop that runs grep over a whole file list per item costs list-size x items; read files once with bash builtins instead (#4091)
Topics: testing shell-and-scripts

Under sudo `log_subcmds` every program start is a log record with its full argv (RCA 0041). `grep -qF "$t" $lists` inside a loop over 1396 tests wrote 1396 x 53 KB per run.

- `$(<file)` and `[[ $s == *"$x"* ]]` / `[[ $s =~ $re ]]` are bash builtins: no exec, no record.
- Gotcha: `$(<file 2>/dev/null)` is NOT the fast read. Any extra redirection makes it a normal empty command, so it returns "" silently. Use `[ -f "$f" ] && x=$(<"$f")`.
- Test it with wrapper scripts first on PATH that log each call's argv bytes, and fail over a limit.
