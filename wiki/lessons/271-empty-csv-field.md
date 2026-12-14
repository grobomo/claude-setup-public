# Lesson: a CSV writer that may leave a field empty needs every reader to skip it (#271)

The status line writes an empty 5-hour percent right after a window reset. Two readers skipped such rows; the router did not, and crashed every tick for 8 minutes, idling two workers. When one reader of a shared file handles a case, grep for every other reader of the same file (`grep -rln usage-limits.csv`) and give each the same guard and a test.

Check: tests/test_route_cards_to_workers.sh A9b; RCA [0020](../rca/0020-router-crash-empty-limit.md).
