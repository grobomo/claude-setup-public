# Lesson: a bash `read -d ''` loop on a pipe reads one byte per syscall, so filter file lists in one python process (#2480)
Topics: shell-and-scripts testing

run-mutation used about 6.8 s of user+sys CPU per call on a 4800-file tree. Timing each stage showed the copy stage was most of it, and `cp` itself was under 1 s: the cost was a `while read -r -d ''` loop that filtered the `git ls-files -z` pipe. A pipe is not seekable, so bash reads it one byte at a time (sys time). The same loop on a file was cheap. The other cost was `git add -A` in the copy (zlib and blob writes); `git update-index --add --info-only` makes the same index entries without writing objects. The call now takes about 1.9 s CPU.

Check: time each stage with `times` (or `time` per stage) before guessing; use `tests/test_run_mutation.sh` (CPU limit 3000 ms).
