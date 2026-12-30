# Lesson: a PR body pastes the test and mutation output, not a one-line claim (#4190)
Topics: testing workers
PR 3759 (#4184) said "4/4 pass" and "tests 1 and 2 FAIL" with no output, and a run-local-tests failure in a send-back went unmentioned; the review could not check either (#4190). Re-run on main, 2026-12-29:

```
$ tools/run-local-tests tools/doing \
  tests/test_doing_tracking_\
refused.sh \
  tools/local-tests.d/doing-\
tracking-refused.conf
ok   bash tests/test_doing.sh
ok   bash tests/test_doing_tracking_
refused.sh
... 33 ok, 0 FAIL, exit 0
$ tools/run-mutation tools/doing \
  'grep -qx tracking' \
  'grep -qx NOLABEL' -- \
  bash tests/test_doing_tracking_\
refused.sh
CAUGHT
  FAIL  1 tracking refused with h..
  FAIL  2 --take does not overrid..
```

So the earlier failure at 0102233 is gone on main. Rule: paste the last lines of each run (exit code included) so the reviewer reads evidence.
