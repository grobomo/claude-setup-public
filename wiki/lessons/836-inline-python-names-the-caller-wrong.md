# Lesson: a caller log that reads argv names inline code by its source text (#836)

The gh shim names a caller from its parent's argv: the first non-option argument. For `python3 -I -c 'CODE'` that is CODE, so route-prs showed up as a code fragment and was the top caller (11.7 calls/min) without anyone seeing it. Fix: the tool sets `GH_CALLER=NAME` and the shim honors it. Same cause of the volume: the same `pr list` was asked once per worker and card each tick; a 20 s file cache serves them all.

Check: `tools/gh-limit-check --by-parent 30` lists route-prs by name; `bash tests/test_gh_shim.sh` (S14, S15).
