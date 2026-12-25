# Lesson: a log line on a critical path must be best effort and capped (#2935)
Topics: master-log merge

The card.merged line is written after the merge, with a 10 s timeout, a missing-file skip and a catch-all, so the log can never fail or slow a merge. Test the helper directly plus a grep that each merge path calls it once (the full sweep fixture is too heavy to reuse).

**Lesson:** a mutation that drops the call site is caught by the grep, one that breaks the helper by the line count.
