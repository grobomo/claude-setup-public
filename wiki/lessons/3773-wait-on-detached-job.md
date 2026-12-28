# Lesson: a detached job needs a bounded foreground --wait, or the run that started it never sees its failure (#3773)
Topics: workers testing

A detached push (#3752) frees the caller, but a run that then ends its turn never learns the push was refused, so a cheap fix waits for a later fix run. Give the job a `--wait STATUSFILE` mode with a time cap under the per-call limit (PUSH_WAIT_S, default 540 s) and distinct exit codes: 0 done, 1 failed (print the log tail), 3 still running (call again). Test each code with a fake hook; one slow hook plus a 1 s cap tests the timeout fast.
