# How to run a mutation check safely (#519)
<!-- Index: Run a mutation check safely || tools/run-mutation: mutate a temp copy, never the real tree (#519) -->

A mutation check breaks your code on purpose to prove a test notices. Do it on a copy, never in place.

```
tools/run-mutation FILE OLD NEW -- \
  bash tests/test_x.sh
```
Prints `CAUGHT` (tests failed, rc 0) or `NOT CAUGHT` (tests passed, rc 1), then the last 5 test lines. OLD must occur exactly once in FILE (else rc 2, nothing runs). FILE is relative to the repo root.

Several mutants: `tools/run-mutation --file M -- CMD...` where M has one `FILE<TAB>OLD<TAB>NEW` per line; each runs from a fresh copy and a summary is printed.

The copy has your uncommitted and untracked files, lives in `$TMPDIR` (or /tmp) and is removed on exit, failure or kill.
