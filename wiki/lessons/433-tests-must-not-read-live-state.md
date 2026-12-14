# Lesson: a test must not read live state (#433)

tests/test_route_remote.sh faked the board, the PR list and ssh, but not the exam results or the "hint" lookup (tools/route-start --hint). Those read the real account. On the manager account the real data happened to fit (32 of 33 passed; fixture card #6 hit the real #6, a card that waits on a gsu hint). On a worker account the worker had no exam pass, so every card went to the real hint command, which failed and counted as "hinted" (fail closed): 4 passed, 29 failed. The test was also not in CI, so nobody saw it.

Rule: every lookup the tool makes goes to a stub or a temp dir. Point HOME and the XDG dirs into the temp dir, and stub each env hook (EXAM, ROUTE_HINT_CMD, ROUTE_MEMINFO ...). Fail-closed code makes this worse: a missing live file looks like a real "no".

Check: run the test as two accounts, and with HOME=/nonexistent. Then break a stub on purpose (hint prints a word, no exam pass): the old 4/29 result must come back.
