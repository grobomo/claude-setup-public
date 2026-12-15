# Lesson: a `pgrep -f NAME` wait loop matches its own shell and never ends (#447)

To wait for a background test run, I wrote `while pgrep -f test_serve_comms_app.sh; do sleep 5; done; ...` as one Bash command. `pgrep -f` matches the full command line of every process (man pgrep: "-f, --full: The pattern is normally only matched against the process name. When -f is set, the full command line is used."). The bash running the loop has that same name in its own command line, so pgrep always found it and the loop ran until the tool timeout.

Rule: do not wait by searching for a name you typed in the same command. Wait on the PID (`wait $pid`, or the harness's task notification), or make the pattern not match itself (`pgrep -f '[t]est_serve_comms_app'`: the regex matches the name, the literal text with brackets does not).

Gotcha when testing this: the shell that runs your test also has the plain name in its command line, so even the bracket pattern "matches". Put the test in a script file and run `bash FILE` from a separate command.

Check: `bash -c 'pgrep -f zzq-marker >/dev/null && echo self-match'` prints `self-match` with no other process named zzq-marker running.
