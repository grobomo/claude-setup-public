# Lesson: a mutation command piped into grep reports the grep's exit code, so a caught mutant reads "NOT CAUGHT" (#4520)
Topics: testing

Wrapping the test as `bash -c 'test | grep -E "FAIL|passed"'` for short output made tools/run-mutation print NOT CAUGHT while the output showed `failed 1`: the pipe returned grep's 0. Use `set -o pipefail` in the wrapper, or pass the test command alone and trim output after.
