# Lesson: check a PR's state before a send-back, a merged PR cannot take it (#2542)
Topics: secretary
<!-- Index: Check PR state before a send-back || #2542 -->

A send-back posted to a merged PR reached nobody (PR 2232, #1728). `secretary` now reads `gh pr view N --json state,mergedAt` and refuses MERGED, CLOSED or unreadable.

**Lesson:** a gate before an action must fail closed: when the state cannot be read, refuse.
**Lesson:** in a bash test, a bare `VAR=x out=$(...)` line leaks VAR to later tests; and a missing `sqlite3` binary makes a count check pass by accident, so use the test's own `rows` helper.
