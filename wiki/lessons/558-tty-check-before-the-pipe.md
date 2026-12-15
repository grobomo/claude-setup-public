# Lesson: decide "is this a terminal?" before the pipe, not inside it (#558)

For #558 the gsu plan goes through less on a terminal and plain text otherwise. The first draft was `{ box; cat plan; } | page`, with `[ -t 0 ]` inside `page`. That test can never pass: in `X | page`, the stdin of `page` is the pipe, not the terminal, so the plan would always be printed as plain text and no test that pipes input in would notice. The fix: `page` takes the name of a function that prints the text, checks the terminal first, and only then runs `"$1" | less`.

A second trap in the test: a harness that ends with `read -r x` waits forever on a pty when nothing types Enter (the plain-text cases), so every such check ran into its 30 s timeout. Use `read -r -t 2`.

Running less as root: `env -i` (drops the caller's LESS, LESSOPEN, LESSKEY*, LESSSECURE_ALLOW), `LESSSECURE=1` (no shell, pipe, editor, :e, log file), `LESSHISTFILE=-`. Source: man less, SECURITY and ENVIRONMENT, https://man7.org/linux/man-pages/man1/less.1.html (the man page is not installed on the reference server: `man -w less` fails).

Check: `bash modules/claude/sudo-window/tests/test_gsu_pager.sh` runs real less on a pty (drive-pty.py) and checks both branches; deleting `LESSSECURE=1` makes check 5 fail.
