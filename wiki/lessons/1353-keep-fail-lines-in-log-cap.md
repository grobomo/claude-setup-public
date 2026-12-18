# Lesson: when capping a log, keep the matching error lines, not only the tail (#1353)

A tail cut drops the line that names the failing check, which is usually earlier than the summary at the end. Keep a few grep-matched lines from the whole log first, then the tail, under the same byte cap.

**Lesson:** gh prefixes log lines with job and step separated by tabs, so match `(^|\s)FAIL`, not `^FAIL`.

Topics: workers testing
