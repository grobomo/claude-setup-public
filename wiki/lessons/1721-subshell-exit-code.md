# Lesson: a variable set inside $(...) is lost, so test an exit code inside the function, not after it (#1721)
Topics: testing bash

`v=$(f)` runs f in a subshell; an `rc=$?` set in f is gone in the caller, so `[ "$rc" = 0 ]` saw an empty string and failed. Fix: chain with `&&` inside f so a non-zero exit shows up in its output.
